// ============================================================
// add_outlet_screen.dart  –  Pixel-perfect Outlet Info Screen
// ============================================================
// pubspec.yaml dependencies:
//   image_picker: ^1.0.7
//   image_cropper: ^5.0.0
//   flutter_svg: ^2.0.9
//   get: ^4.6.6
//
// Keep your existing controllers, models, routes, common widgets.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../common_view/city_sheet.dart';
import '../../common_view/state_sheet.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/details_controller.dart';
import '../../controllers/my_outlets_controller.dart';
import '../../models/user_businesses_res.dart';
import '../../services/api_service.dart';
import '../../utils/appRoutesStrings.dart';

// ── Design tokens ─────────────────────────────────────────────────────────────
const Color _dark = Color(0xFF1A1A1A);
const Color _labelColor = Color(0xFF6B6B6B);
const Color _hintColor = Color(0xFFAAAAAA);
const Color _borderColor = Color(0xFFE4E4E4);
const Color _sectionBg = Color(0xFFFFFFFF);
const Color _pageBg = Color(0xFFF5F5F5);
const Color _primaryBlack = Color(0xFF1A1A1A);
const String _font = 'Inter';

class AddOutletScreen extends StatefulWidget {
  final bool isEditMode;
  final SellerBusiness? outletData;

  const AddOutletScreen({
    super.key,
    this.isEditMode = false,
    this.outletData,
  });

  @override
  State<AddOutletScreen> createState() => _AddOutletScreenState();
}

class _AddOutletScreenState extends State<AddOutletScreen> {
  // ── Controllers ───────────────────────────────────────────────────────────
  final DetailsController controller = Get.put(DetailsController());
  final DashboardController dashboardController =
      Get.put(DashboardController());
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // ── Local state ───────────────────────────────────────────────────────────
  List<String> existingImageUrls = [];
  // Outlet logo: either a freshly picked local file, or an existing remote URL
  // (edit mode). Only one is set at a time.
  File? _logoFile;
  String? _existingLogoUrl;
  bool _isFetchingLocation = false;

  // Business type options
  final List<String> businessTypes = ['restaurant', 'cafe', 'hotel'];
  String? _selectedBusinessType;

  // Open days
  final List<String> weekDays = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat'
  ];
  final Set<String> selectedDays = {'Sun'}; // Sun pre-selected as per design

  // Text controllers for address fields (to mirror the labelled design)
  final TextEditingController _address1Ctrl = TextEditingController();
  final TextEditingController _address2Ctrl = TextEditingController();
  final TextEditingController _landmarkCtrl = TextEditingController();
  final TextEditingController _zipCtrl = TextEditingController();
  final TextEditingController _editReasonCtrl = TextEditingController();
  final TextEditingController _outletNameCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  AutovalidateMode _autoValidateMode = AutovalidateMode.disabled;
  String _daysErrorMessage = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (widget.isEditMode && widget.outletData != null) {
      final o = widget.outletData!;
      _outletNameCtrl.text = o.outletName ?? '';
      _selectedBusinessType = o.businessType;
      _address1Ctrl.text = o.location?.address ?? '';
      _address2Ctrl.text = o.location?.address2 ?? '';
      _landmarkCtrl.text = o.location?.landmark ?? '';
      // Restore the saved open days (replacing the default pre-selection);
      // dynamic from the outlet data, never hardcoded.
      final savedDays = o.outletDays;
      if (savedDays != null && savedDays.isNotEmpty) {
        selectedDays
          ..clear()
          ..addAll(savedDays);
      }
      _zipCtrl.text = o.location?.pincode ?? '';
      existingImageUrls = o.outletImages ?? [];
      _existingLogoUrl = (o.logo != null && o.logo!.isNotEmpty) ? o.logo : null;

      if (o.location?.state != null) {
        try {
          await controller.updateStateByName(
            o.location!.state!,
            cityName: o.location?.city,
          );
        } catch (_) {}
      }

      if (o.outletTime != null && o.outletTime!.contains('-')) {
        final parts = o.outletTime!.split('-');
        if (parts.length == 2) {
          try {
            controller.openTime = _parseTime(parts[0].trim());
            controller.closeTime = _parseTime(parts[1].trim());
          } catch (_) {}
        }
      }
      if (mounted) setState(() {});
    }
  }

  TimeOfDay _parseTime(String s) {
    // Handles both 12-hour ("10:00 PM", incl. the narrow no-break space Flutter
    // inserts before AM/PM) and 24-hour ("22:00") strings. The AM/PM meridiem
    // MUST be applied — otherwise "10:00 PM" collapses to 10:00 AM.
    s = s.trim().toUpperCase();
    final isPm = s.contains('PM');
    final isAm = s.contains('AM');
    final cleaned = s.replaceAll('AM', '').replaceAll('PM', '');

    int h = 0, m = 0;
    if (cleaned.contains(':')) {
      final p = cleaned.split(':');
      h = int.parse(p[0].replaceAll(RegExp(r'[^\d]'), ''));
      m = int.parse(p[1].replaceAll(RegExp(r'[^\d]'), ''));
    } else {
      h = int.parse(cleaned.replaceAll(RegExp(r'[^\d]'), ''));
    }

    // 12-hour → 24-hour only when a meridiem is present.
    if (isPm && h != 12) {
      h += 12; // 1–11 PM → 13–23
    }
    if (isAm && h == 12) {
      h = 0; // 12 AM → 00
    }
    return TimeOfDay(hour: h % 24, minute: m % 60);
  }

  void _showNotification(String message, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── Validation ────────────────────────────────────────────────────────────
  bool _validate() {
    setState(() {
      _autoValidateMode = AutovalidateMode.onUserInteraction;
    });

    bool ok = _formKey.currentState?.validate() ?? false;
    if (_selectedBusinessType == null || _selectedBusinessType!.isEmpty) {
      ok = false;
    }
    final totalImages =
        (controller.images?.length ?? 0) + existingImageUrls.length;
    if (totalImages == 0) {
      controller.errorMessageOutletImages('Please select at least one image');
      ok = false;
    } else {
      controller.errorMessageOutletImages('');
    }
    if (controller.openTime == null) {
      controller.startTimeErrorMessage('Please select start time');
      ok = false;
    } else {
      controller.startTimeErrorMessage('');
    }
    if (controller.closeTime == null) {
      controller.endTimeErrorMessage('Please select end time');
      ok = false;
    } else {
      controller.endTimeErrorMessage('');
    }
    if (controller.selectedState == null) {
      controller.stateErrorMessage('Please select state');
      ok = false;
    } else {
      controller.stateErrorMessage('');
    }
    if (controller.selectedCity == null) {
      controller.cityErrorMessage('Please select city');
      ok = false;
    } else {
      controller.cityErrorMessage('');
    }
    if (selectedDays.isEmpty) {
      setState(() {
        _daysErrorMessage = 'Please select at least one open day';
      });
      ok = false;
    } else {
      setState(() {
        _daysErrorMessage = '';
      });
    }

    controller.update();
    return ok;
  }

  // ── Image picker ──────────────────────────────────────────────────────────
  void _showImagePicker() {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => CupertinoActionSheet(
        title: const Text('Select Image'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(context);
              _pickImage(ImageSource.gallery);
            },
            child: const Text('Choose from Gallery'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(context);
              _pickImage(ImageSource.camera);
            },
            child: const Text('Take a Photo'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          isDefaultAction: true,
          child: const Text('Cancel', style: TextStyle(color: Colors.red)),
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked == null) return;
    final cropped = await ImageCropper().cropImage(
      sourcePath: picked.path,
      aspectRatio: const CropAspectRatio(ratioX: 2, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop Image',
          toolbarColor: const Color(0xFF1A1A1A),
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: true,
          hideBottomControls: false,
        ),
        IOSUiSettings(title: 'Crop Image', aspectRatioLockEnabled: true),
      ],
    );
    if (cropped != null) {
      final count = (controller.images?.length ?? 0) + existingImageUrls.length;
      if (count < 4) {
        setState(() => controller.images?.add(File(cropped.path)));
        controller.update();
      } else {
        Get.snackbar('Limit reached', 'You can only upload 4 images');
      }
    }
  }

  // ── Logo picker ───────────────────────────────────────────────────────────
  void _showLogoPicker() {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => CupertinoActionSheet(
        title: const Text('Select Logo'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(context);
              _pickLogo(ImageSource.gallery);
            },
            child: const Text('Choose from Gallery'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(context);
              _pickLogo(ImageSource.camera);
            },
            child: const Text('Take a Photo'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          isDefaultAction: true,
          child: const Text('Cancel', style: TextStyle(color: Colors.red)),
        ),
      ),
    );
  }

  Future<void> _pickLogo(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked == null) return;
    final cropped = await ImageCropper().cropImage(
      sourcePath: picked.path,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop Logo',
          toolbarColor: const Color(0xFF1A1A1A),
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: true,
          hideBottomControls: false,
        ),
        IOSUiSettings(title: 'Crop Logo', aspectRatioLockEnabled: true),
      ],
    );
    if (cropped != null) {
      setState(() {
        _logoFile = File(cropped.path);
        _existingLogoUrl = null; // replacing any previous logo
      });
    }
  }

  // ── Time pickers ──────────────────────────────────────────────────────────
  Future<void> _pickTime(BuildContext ctx, bool isOpen) async {
    final init = DateTime(
      2024,
      1,
      1,
      isOpen
          ? (controller.openTime?.hour ?? 9)
          : (controller.closeTime?.hour ?? 21),
      isOpen
          ? (controller.openTime?.minute ?? 0)
          : (controller.closeTime?.minute ?? 0),
    );
    DateTime picked = init;

    await showCupertinoModalPopup(
      context: ctx,
      builder: (_) => Container(
        height: 300,
        color: Colors.white,
        child: Column(
          children: [
            Container(
              height: 50,
              color: Colors.grey[100],
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    child: const Text('Cancel'),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                  CupertinoButton(
                    child: const Text('Done'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        if (isOpen) {
                          controller.openTime = TimeOfDay.fromDateTime(picked);
                          controller.startTimeErrorMessage('');
                        } else {
                          controller.closeTime = TimeOfDay.fromDateTime(picked);
                          controller.endTimeErrorMessage('');
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.time,
                initialDateTime: init,
                use24hFormat: false,
                onDateTimeChanged: (v) => picked = v,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Submit ────────────────────────────────────────────────────────────────
  Future<void> _onGetStarted() async {
    if (!_validate()) {
      _showNotification('Please fill in all required fields marked in red');
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }

    try {
      controller.isLoadingOutlet.value = true;

      // Upload new local images
      List<String> uploadedUrls = [];
      for (final f in controller.images ?? []) {
        final url = await dashboardController.uploadImage(f);
        if (url == null) {
          _showNotification('Image upload failed. Please try again.');
          return;
        }
        uploadedUrls.add(url);
      }

      final finalImages = [...existingImageUrls, ...uploadedUrls];

      // Upload the logo if a new one was picked; otherwise keep the existing URL.
      String? logoUrl = _existingLogoUrl;
      if (_logoFile != null) {
        logoUrl = await dashboardController.uploadImage(_logoFile!);
        if (logoUrl == null) {
          _showNotification('Logo upload failed. Please try again.');
          return;
        }
      }

      // 2b. Validate pincode against selected State & City
      final zip = _zipCtrl.text.trim();
      final selectedStateName = (controller.selectedState?.name ?? '').toLowerCase();
      final selectedCityName = (controller.selectedCity?.name ?? '').toLowerCase();
      if (zip.length == 6) {
        try {
          final pinRes = await http
              .get(Uri.parse('https://api.postalpincode.in/pincode/$zip'))
              .timeout(const Duration(seconds: 6));
          if (pinRes.statusCode == 200) {
            final decoded = jsonDecode(pinRes.body);
            if (decoded is List && decoded.isNotEmpty) {
              final entry = decoded[0];
              if (entry['Status'] == 'Error' ||
                  entry['PostOffice'] == null ||
                  (entry['PostOffice'] as List).isEmpty) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid 6-digit Indian pincode.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }
              final postOffices = entry['PostOffice'] as List;
              final matches = postOffices.any((po) {
                final st = (po['State'] ?? '').toString().toLowerCase();
                final dist = (po['District'] ?? '').toString().toLowerCase();
                final reg = (po['Region'] ?? '').toString().toLowerCase();
                final div = (po['Division'] ?? '').toString().toLowerCase();
                final stateOk = selectedStateName.isEmpty || st == selectedStateName;
                final cityOk = selectedCityName.isEmpty ||
                    dist.contains(selectedCityName) ||
                    selectedCityName.contains(dist) ||
                    reg.contains(selectedCityName) ||
                    div.contains(selectedCityName);
                return stateOk && cityOk;
              });
              if (!matches) {
                final actualCity = postOffices.first['District'] ?? '';
                final actualState = postOffices.first['State'] ?? '';
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Pincode $zip belongs to $actualCity, $actualState — not ${controller.selectedCity?.name}, ${controller.selectedState?.name}.',
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                return;
              }
            }
          }
        } catch (_) {
          // If network/API is unreachable, don't block submission
        }
      }

      // 2c. Geocode manual address if lat/long are still 0
      if (controller.lat.value == 0.0 && controller.long.value == 0.0) {
        try {
          final query = [
            _address1Ctrl.text.trim(),
            controller.selectedCity?.name ?? '',
            controller.selectedState?.name ?? '',
            zip,
            'India',
          ].where((e) => e.isNotEmpty).join(', ');
          final locs = await locationFromAddress(query);
          if (locs.isNotEmpty) {
            controller.lat.value = locs.first.latitude;
            controller.long.value = locs.first.longitude;
          }
        } catch (_) {}
      }

      if (widget.isEditMode) {
        final reason = _editReasonCtrl.text.trim();
        if (reason.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Please enter a reason for editing this outlet.'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
        try {
          final reqRes = await http.post(
            Uri.parse('https://kupan-backend.vercel.app/api/v1/outlet/${widget.outletData?.id ?? ''}/request-action'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'vendorId': '',
              'outletName': _outletNameCtrl.text.trim(),
              'action': 'edit',
              'reason': reason,
            }),
          );
          if (reqRes.statusCode == 201 && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Edit request sent to KUPAN Admin!'),
                backgroundColor: Colors.blue,
              ),
            );
            Navigator.of(context).pop();
            return;
          }
        } catch (_) {}
      }

      final payload = _buildPayload(finalImages, logoUrl);

      if (widget.isEditMode && widget.outletData != null) {
        final myOutletsController = Get.find<MyOutletsController>();
        await myOutletsController.updateBusiness(
            widget.outletData!.id ?? '', payload);
      } else {
        final apiService = ApiService();
        final response = await apiService.addBusiness(payload);
        final data = jsonDecode(response.body);
        if (response.statusCode == 200 && data['success'] == true) {
          controller.images?.clear();
          await MyOutletsController.refreshOutlets();

          final isFirstTime = Get.arguments is Map && Get.arguments['isFirstTime'] == true;

          if (isFirstTime) {
            // Show verification dialog informing vendor about 24-hour review
            bool isNavigating = false;
            await Get.dialog(
              StatefulBuilder(
                builder: (context, setDialogState) => Dialog(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEF3C7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.verified_user_outlined,
                            color: Color(0xFFD97706),
                            size: 36,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Outlet Submitted!',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Inter',
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Your outlet has been submitted successfully. Your account is under review and will be verified by the Kupan team within 24 hours.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF4B5563),
                            fontFamily: 'Inter',
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1A1A1A),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: isNavigating
                                ? null
                                : () async {
                                    setDialogState(() {
                                      isNavigating = true;
                                    });
                                    Get.offAllNamed(AppRoutes.dashboard);
                                  },
                            child: isNavigating
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'Got it',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              barrierDismissible: false,
            );
          } else {
            Get.back();
            _showNotification('Outlet added successfully!', isError: false);
          }
        } else {
          _showNotification(data['message'] ?? 'Failed to add outlet');
        }
      }
    } catch (e) {
      _showNotification('Something went wrong: $e');
    } finally {
      controller.isLoadingOutlet.value = false;
    }
  }

  Map<String, dynamic> _buildPayload(List<String> images, String? logo) {
    final openStr = controller.openTime?.format(Get.context!) ?? '';
    final closeStr = controller.closeTime?.format(Get.context!) ?? '';
    final lat = controller.lat.value != 0.0
        ? controller.lat.value
        : (widget.outletData?.location?.lat ?? 0.0);
    final long = controller.long.value != 0.0
        ? controller.long.value
        : (widget.outletData?.location?.long ?? 0.0);
    return {
      'outletName': _outletNameCtrl.text.trim(),
      'businessName': _outletNameCtrl.text.trim(),
      'businessType': _selectedBusinessType,
      'outletTime': '$openStr - $closeStr',
      'outletImages': images,
      'logo': logo ?? '',
      'outletDays': selectedDays.toList(),
      'location': {
        'address': _address1Ctrl.text.trim(),
        'address2': _address2Ctrl.text.trim(),
        'landmark': _landmarkCtrl.text.trim(),
        'city': controller.selectedCity?.name ?? '',
        'state': controller.selectedState?.name ?? '',
        'pincode': _zipCtrl.text.trim(),
        'lat': lat,
        'long': long,
      },
    };
  }

  void _handleBackNavigation() {
    Navigator.of(context).pop();
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Scaffold(
        backgroundColor: _pageBg,
        appBar: _buildAppBar(),
        body: Form(
          key: _formKey,
          autovalidateMode: _autoValidateMode,
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                child: Column(
                  children: [
                    _buildOutletInfoCard(),
                    const SizedBox(height: 12),
                    _buildOutletAddressCard(),
                    const SizedBox(height: 12),
                    _buildOpenDaysCard(),
                  ],
                ),
              ),
            // Sticky bottom button
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomButton(),
            ),
          ],
        ),
      ),
    ),
  );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _pageBg,
      elevation: 0,
      centerTitle: true,
      title: Text(
        widget.isEditMode ? 'Edit Business' : 'Add Your Business',
        style: const TextStyle(
          color: _dark,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamily: _font,
        ),
      ),
      leading: GestureDetector(
        onTap: _handleBackNavigation,
        child: Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: _borderColor, width: 1.5),
            color: Colors.white,
          ),
          child: const Icon(Icons.chevron_left_rounded, color: _dark, size: 22),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION 1: OUTLET INFO
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildOutletInfoCard() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('OUTLET INFO'),
          const SizedBox(height: 14),

          // Logo picker
          _buildLabeledField(
            label: 'OUTLET LOGO',
            child: _buildLogoPicker(),
          ),
          const SizedBox(height: 16),

          // Image thumbnails row
          _buildImageRow(),
          const SizedBox(height: 16),

          // Outlet Name
          _buildLabeledField(
            label: 'OUTLET NAME',
            child: _InputField(
              controller: _outletNameCtrl,
              hint: 'Enter your name',
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                UpperCaseTextFormatter(),
              ],
              validator: (v) {
                if (v == null || v.trim().isEmpty)
                  return 'Please enter outlet name';
                if (v.trim().length < 2)
                  return 'At least 2 characters required';
                return null;
              },
            ),
          ),
          const SizedBox(height: 14),

          // Business Type
          _buildLabeledField(
            label: 'BUSINESS TYPE',
            child: _buildBusinessTypeDropdown(),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoPicker() {
    final hasLogo = _logoFile != null ||
        (_existingLogoUrl != null && _existingLogoUrl!.isNotEmpty);

    Widget preview;
    if (_logoFile != null) {
      preview = Image.file(_logoFile!, fit: BoxFit.cover);
    } else if (_existingLogoUrl != null && _existingLogoUrl!.isNotEmpty) {
      preview = Image.network(
        _existingLogoUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image, color: _hintColor),
      );
    } else {
      preview = const SizedBox();
    }

    return Row(
      children: [
        SizedBox(
          width: 84,
          height: 84,
          child: hasLogo
              ? Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 84, height: 84, child: preview),
                    ),
                    Positioned(
                      top: -6,
                      right: -6,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _logoFile = null;
                          _existingLogoUrl = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.cancel,
                              color: Colors.red, size: 22),
                        ),
                      ),
                    ),
                  ],
                )
              : GestureDetector(
                  onTap: _showLogoPicker,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: _borderColor, width: 1.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_a_photo_outlined, color: _dark, size: 24),
                        SizedBox(height: 4),
                        Text('Add Logo',
                            style: TextStyle(
                                color: _labelColor,
                                fontSize: 10,
                                fontFamily: _font)),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            hasLogo
                ? 'Tap ✕ to remove, or add a new one after removing.'
                : 'Add a square logo for your outlet (optional).',
            style: const TextStyle(
                color: _labelColor, fontSize: 12, fontFamily: _font),
          ),
        ),
      ],
    );
  }

  Widget _buildImageRow() {
    final localImages = controller.images ?? [];
    final totalCount = localImages.length + existingImageUrls.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Existing + local image thumbnails
            ...List.generate(
                localImages.length,
                (i) => _buildThumb(
                      child: Image.file(File(localImages[i].path),
                          fit: BoxFit.cover),
                      onRemove: () => setState(() {
                        controller.images?.removeAt(i);
                        controller.update();
                      }),
                    )),
            ...List.generate(
                existingImageUrls.length,
                (i) => _buildThumb(
                      child: Image.network(
                        existingImageUrls[i],
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image, color: _hintColor),
                      ),
                      onRemove: () =>
                          setState(() => existingImageUrls.removeAt(i)),
                    )),

            // Upload button (show if < 4 images)
            if (totalCount < 4)
              GestureDetector(
                onTap: _showImagePicker,
                child: Container(
                  width: 72,
                  height: 72,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: _borderColor,
                      width: 1.5,
                      style: BorderStyle.solid,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.upload_rounded, color: _dark, size: 26),
                    ],
                  ),
                ),
              ),
          ],
        ),

        // Error message
        Obx(() => controller.errorMessageOutletImages.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  controller.errorMessageOutletImages.value,
                  style: const TextStyle(
                      color: Colors.red, fontSize: 12, fontFamily: _font),
                ),
              )
            : const SizedBox()),

        // Add image count
        if (totalCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Add Image $totalCount/4',
              style: const TextStyle(
                color: _labelColor,
                fontSize: 12,
                fontFamily: _font,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildThumb({required Widget child, required VoidCallback onRemove}) {
    return Container(
      width: 72,
      height: 72,
      margin: const EdgeInsets.only(right: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 72, height: 72, child: child),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessTypeDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedBusinessType,
      hint: const Text(
        'Select business type',
        style: TextStyle(color: _hintColor, fontSize: 15, fontFamily: _font),
      ),
      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _dark),
      decoration: InputDecoration(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _dark),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.red),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        filled: true,
        fillColor: Colors.white,
      ),
      style: const TextStyle(
        color: _dark,
        fontSize: 15,
        fontFamily: _font,
        fontWeight: FontWeight.w400,
      ),
      items: businessTypes
          .map((t) => DropdownMenuItem(
                value: t,
                child: Text(t[0].toUpperCase() + t.substring(1)),
              ))
          .toList(),
      onChanged: (v) => setState(() => _selectedBusinessType = v),
      validator: (v) =>
          (v == null || v.isEmpty) ? 'Please select business type' : null,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION 2: OUTLET ADDRESS
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildOutletAddressCard() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('OUTLET ADDRESS'),
          const SizedBox(height: 16),

          // Use current location
          _isFetchingLocation
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text('Getting current location...',
                        style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF2E7D32),
                            fontFamily: _font,
                            fontWeight: FontWeight.w600)),
                  ],
                )
              : GestureDetector(
                  onTap: () async {
                    setState(() => _isFetchingLocation = true);
                    try {
                      await controller.getCurrentLocation();
                      if (mounted) {
                        setState(() {
                          _address1Ctrl.text =
                              controller.addressLine1Controller.text;
                          _address2Ctrl.text =
                              controller.addressLine2Controller.text;
                          _landmarkCtrl.text =
                              controller.landmarkController.text;
                          _zipCtrl.text = controller.zipCodeController.text;
                        });
                      }
                    } catch (e) {
                      Get.snackbar('Error',
                          e.toString().replaceFirst('Exception: ', ''));
                    } finally {
                      if (mounted) setState(() => _isFetchingLocation = false);
                    }
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: const Color(0xFF2E7D32), width: 2),
                        ),
                        child: const Icon(Icons.my_location,
                            size: 12, color: Color(0xFF2E7D32)),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Use current location',
                        style: TextStyle(
                          color: Color(0xFF2E7D32),
                          fontSize: 15,
                          fontFamily: _font,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
          const SizedBox(height: 20),

          // Address Line 1
          _buildLabeledField(
            label: 'ADDRESS LINE 1',
            child: _InputField(
              controller: _address1Ctrl,
              hint: 'Address line 1',
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Please enter address' : null,
            ),
          ),
          const SizedBox(height: 14),

          // Address Line 2
          _buildLabeledField(
            label: 'ADDRESS LINE 2',
            child: _InputField(
              controller: _address2Ctrl,
              hint: 'Address line 2',
            ),
          ),
          const SizedBox(height: 14),

          // Landmark
          _buildLabeledField(
            label: 'LANDMARK',
            child: _InputField(
              controller: _landmarkCtrl,
              hint: 'Landmark',
            ),
          ),
          const SizedBox(height: 14),

          // State + City row
          Row(
            children: [
              Expanded(
                child: _buildLabeledField(
                  label: 'STATE',
                  child: Obx(
                    () => _DropdownTile(
                      value: controller.selectedState?.name,
                      hint: 'State',
                      hasError: controller.stateErrorMessage.isNotEmpty,
                      errorText: controller.stateErrorMessage.value,
                      onTap: () async {
                        await Get.bottomSheet(StateSheet());
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildLabeledField(
                  label: 'CITY',
                  child: Obx(
                    () => _DropdownTile(
                      value: controller.selectedCity?.name,
                      hint: 'City',
                      hasError: controller.cityErrorMessage.isNotEmpty,
                      errorText: controller.cityErrorMessage.value,
                      onTap: () async {
                        if (controller.selectedState == null) {
                          Get.snackbar('Error', 'Please select state first');
                          return;
                        }
                        await Get.bottomSheet(CitySheet());
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Edit Reason (only in Edit Mode)
          if (widget.isEditMode) ...[
            const SizedBox(height: 14),
            _buildLabeledField(
              label: 'REASON FOR EDIT *',
              child: TextFormField(
                controller: _editReasonCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'e.g. Updating outlet address or timings',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
              ),
            ),
          ],

          // Zip Code
          _buildLabeledField(
            label: 'ZIP CODE',
            child: _InputField(
              controller: _zipCtrl,
              hint: 'Zip Code',
              inputType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              validator: (v) {
                if (v == null || v.isEmpty) return 'Please enter zip code';
                if (v.length != 6) return 'Zip code must be 6 digits';
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION 3: OPEN DAYS
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildOpenDaysCard() {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('OPEN DAYS'),
          const SizedBox(height: 16),

          // Select open days label & All Days checkbox
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'SELECT OPEN DAYS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _labelColor,
                  letterSpacing: 0.6,
                  fontFamily: _font,
                ),
              ),
              InkWell(
                onTap: () {
                  setState(() {
                    if (selectedDays.length == weekDays.length) {
                      selectedDays.clear();
                    } else {
                      selectedDays.addAll(weekDays);
                    }
                  });
                },
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: Checkbox(
                          value: selectedDays.length == weekDays.length,
                          activeColor: _primaryBlack,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                selectedDays.addAll(weekDays);
                              } else {
                                selectedDays.clear();
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'All Days Open',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _dark,
                          fontFamily: _font,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Day chips
          _buildDayChips(),
          if (_daysErrorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _daysErrorMessage,
                style: const TextStyle(
                  color: Colors.red,
                  fontSize: 12,
                  fontFamily: _font,
                ),
              ),
            ),
          const SizedBox(height: 20),

          // Start Time + End Time
          Obx(
            () => Row(
              children: [
                Expanded(
                  child: _buildLabeledField(
                    label: 'START TIME',
                    child: _TimeTile(
                      value: controller.openTime?.format(context),
                      hint: 'Start Time',
                      onTap: () => _pickTime(context, true),
                      errorText: controller.startTimeErrorMessage.value,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildLabeledField(
                    label: 'END TIME',
                    child: _TimeTile(
                      value: controller.closeTime?.format(context),
                      hint: 'End Time',
                      onTap: () => _pickTime(context, false),
                      errorText: controller.endTimeErrorMessage.value,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: weekDays.map((day) {
        final selected = selectedDays.contains(day);
        return GestureDetector(
          onTap: () => setState(() {
            if (selected) {
              selectedDays.remove(day);
            } else {
              selectedDays.add(day);
            }
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? _primaryBlack : Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? _primaryBlack : _borderColor,
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  day,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : _dark,
                    fontFamily: _font,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () => setState(() => selectedDays.remove(day)),
                    child:
                        const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Bottom button ─────────────────────────────────────────────────────────
  Widget _buildBottomButton() {
    return Container(
      color: _pageBg,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      child: Obx(
        () => SizedBox(
          height: 54,
          child: ElevatedButton(
            onPressed: controller.isLoadingOutlet.value ? null : _onGetStarted,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryBlack,
              disabledBackgroundColor: _primaryBlack.withOpacity(0.6),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: controller.isLoadingOutlet.value
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5),
                  )
                : const Text(
                    'Get Started',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFamily: _font,
                      letterSpacing: 0.3,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  // ── Shared labeled-field wrapper ──────────────────────────────────────────
  Widget _buildLabeledField({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _labelColor,
            letterSpacing: 0.6,
            fontFamily: _font,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  @override
  void dispose() {
    _outletNameCtrl.dispose();
    _address1Ctrl.dispose();
    _address2Ctrl.dispose();
    _landmarkCtrl.dispose();
    _zipCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared small widgets
// ─────────────────────────────────────────────────────────────────────────────

/// White card with rounded corners and subtle shadow
class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _sectionBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// ALL-CAPS section title
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _dark,
        letterSpacing: 0.8,
        fontFamily: _font,
      ),
    );
  }
}

/// Reusable plain text input field
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

class _InputField extends StatelessWidget {
  const _InputField({
    required this.controller,
    required this.hint,
    this.inputType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType inputType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: inputType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(
        fontSize: 15,
        color: _dark,
        fontFamily: _font,
        fontWeight: FontWeight.w400,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          fontSize: 15,
          color: _hintColor,
          fontFamily: _font,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _dark, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Colors.red),
        ),
      ),
    );
  }
}

/// Dropdown-style tap tile (for State/City)
class _DropdownTile extends StatelessWidget {
  const _DropdownTile({
    required this.hint,
    required this.onTap,
    this.value,
    this.hasError = false,
    this.errorText,
  });

  final String? value;
  final String hint;
  final VoidCallback onTap;
  final bool hasError;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasError ? Colors.red : _borderColor,
                width: 1.4,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value ?? hint,
                    style: TextStyle(
                      fontSize: 15,
                      fontFamily: _font,
                      color: value != null ? _dark : _hintColor,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: _dark, size: 20),
              ],
            ),
          ),
        ),
        if (hasError && (errorText?.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText!,
              style: const TextStyle(
                  color: Colors.red, fontSize: 12, fontFamily: _font),
            ),
          ),
      ],
    );
  }
}

/// Time selector tile
class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.hint,
    required this.onTap,
    this.value,
    this.errorText,
  });

  final String? value;
  final String hint;
  final VoidCallback onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: (errorText?.isNotEmpty ?? false)
                    ? Colors.red
                    : _borderColor,
                width: 1.4,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value ?? hint,
                    style: TextStyle(
                      fontSize: 15,
                      fontFamily: _font,
                      color: value != null ? _dark : _hintColor,
                    ),
                  ),
                ),
                const Icon(Icons.access_time_rounded, color: _dark, size: 18),
              ],
            ),
          ),
        ),
        if (errorText?.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText!,
              style: const TextStyle(
                  color: Colors.red, fontSize: 12, fontFamily: _font),
            ),
          ),
      ],
    );
  }
}

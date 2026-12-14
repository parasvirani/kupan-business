import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../../const/color_const.dart';
import '../../controllers/dashboard_controller.dart';
import '../../models/kupans_list_res.dart';
import '../../utils/utils.dart';
import 'add_kupan_view.dart';

/// Read-only details for a single kupan. Opened by tapping a list item.
/// Editing routes to [AddKupanView]; because an edit sends the coupon back for
/// admin re-review, the screen refreshes to reflect the new (Pending) status.
class KupanDetailsScreen extends StatefulWidget {
  final KupanData kupan;
  const KupanDetailsScreen({super.key, required this.kupan});

  @override
  State<KupanDetailsScreen> createState() => _KupanDetailsScreenState();
}

class _KupanDetailsScreenState extends State<KupanDetailsScreen> {
  String? _requestedAction;
  DateTime? _scheduledRemoveAt;
  String? _scheduledAction;
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadActionStatus() async {
    try {
      final res = await http.get(
        Uri.parse('https://kupan-backend.vercel.app/api/v1/kupan/${widget.kupan.id}/action-status'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'];
        if (data != null && mounted) {
          final req = data['statusActionRequest']?.toString();
          final remStr = data['scheduledRemoveAt']?.toString();
          final act = data['scheduledAction']?.toString();
          setState(() {
            _requestedAction = (req == 'pause_requested' || req == 'cancel_requested') ? req : null;
            _scheduledAction = act;
            _scheduledRemoveAt = remStr != null ? DateTime.tryParse(remStr)?.toLocal() : null;
          });
          if (_scheduledRemoveAt != null) {
            _startTimer();
          }
        }
      }
    } catch (_) {}
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _updateRemaining();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateRemaining());
  }

  void _updateRemaining() {
    if (_scheduledRemoveAt == null || !mounted) return;
    final diff = _scheduledRemoveAt!.difference(DateTime.now());
    setState(() {
      _remaining = diff.isNegative ? Duration.zero : diff;
    });
  }

  void _showSevenDayPopup(int daysLeft) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(20))),
        backgroundColor: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(size(22)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: size(54),
                height: size(54),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.schedule_rounded, color: Colors.orange, size: 30),
              ),
              SizedBox(height: size(14)),
              Text(
                '7-Day Lock Active',
                style: TextStyle(fontSize: size(17), fontWeight: FontWeight.w700, fontFamily: 'Urbanist', color: _dark),
              ),
              SizedBox(height: size(8)),
              Text(
                'You cannot pause or cancel a coupon within 7 days of creating it. Please try again after $daysLeft day(s).',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: size(13), height: 1.45, color: Colors.grey[700], fontFamily: 'Urbanist'),
              ),
              SizedBox(height: size(18)),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _dark,
                    padding: EdgeInsets.symmetric(vertical: size(12)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                  ),
                  child: const Text('Got It', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
  final DashboardController dashboardController =
      Get.put(DashboardController());

  static const Color _dark = Color(0xFF1A1A1A);
  static const List<String> _weekOrder = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat'
  ];

  late KupanData kupan;

  @override
  void initState() {
    super.initState();
    kupan = widget.kupan;
    _loadActionStatus();
  }

  ({String label, Color color}) _status() {
    if (kupan.isCancelled == true) {
      return (label: 'Cancelled', color: const Color(0xFFEF4444));
    } else if (kupan.isPaused == true) {
      return (label: 'Paused', color: const Color(0xFFF59E0B));
    } else if (kupan.isVerified == true) {
      return (label: 'Approved', color: const Color(0xFF12B76A));
    }
    return (label: 'Pending', color: const Color(0xFFF59E0B));
  }

  Future<void> _onEdit() async {
    final result = await Get.to(() => AddKupanView(kupanToEdit: kupan));
    if (result == true) {
      // Edit went to admin for re-review; leave details so the refreshed list
      // (now showing the Pending badge) is visible.
      Get.back(result: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status();
    final imageUrl =
        kupan.kupanImages?.isNotEmpty == true ? kupan.kupanImages![0] : null;
    final address = kupan.getOutletAddress() ?? kupan.outletAddress ?? '';
    final outletName = kupan.getOutletName() ?? kupan.outletName ?? '';
    final days = kupan.kupanDays ?? [];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: _dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Get.back(),
        ),
        centerTitle: true,
        title: Text(
          'Coupon Details',
          style: TextStyle(
            fontSize: size(18),
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontFamily: 'Urbanist',
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(size(16), size(16), size(16), size(100)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image + status
            ClipRRect(
              borderRadius: BorderRadius.circular(size(14)),
              child: SizedBox(
                height: size(190),
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    imageUrl != null
                        ? Image.network(imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _placeholder())
                        : _placeholder(),
                    Positioned(
                      top: size(10),
                      left: size(10),
                      child: _pill(s.label, s.color),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: size(16)),

            // Title
            Text(
              kupan.title ?? 'Coupon',
              style: TextStyle(
                fontSize: size(20),
                fontWeight: FontWeight.w700,
                color: _dark,
                fontFamily: 'Urbanist',
              ),
            ),
            if ((kupan.description ?? '').trim().isNotEmpty) ...[
              SizedBox(height: size(6)),
              Text(
                kupan.description!.trim(),
                style: TextStyle(
                  fontSize: size(14),
                  color: ColorConst.grey,
                  fontFamily: 'Urbanist',
                ),
              ),
            ],
            SizedBox(height: size(16)),

            // Info card
            _card(
              child: Column(
                children: [
                  if (outletName.isNotEmpty)
                    _infoRow(Icons.store_outlined, 'Outlet', outletName),
                  if (address.isNotEmpty)
                    _infoRow(Icons.location_on_outlined, 'Address', address),
                ],
              ),
            ),
            SizedBox(height: size(14)),

            // Offer days
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('OFFER DAYS',
                      style: TextStyle(
                        fontSize: size(12),
                        fontWeight: FontWeight.w700,
                        color: ColorConst.grey,
                        letterSpacing: 0.5,
                        fontFamily: 'Urbanist',
                      )),
                  SizedBox(height: size(10)),
                  Wrap(
                    spacing: size(8),
                    runSpacing: size(8),
                    children: _weekOrder.map((d) {
                      final on = days.any((x) =>
                          x.toLowerCase().startsWith(d.toLowerCase()));
                      return Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: size(12), vertical: size(6)),
                        decoration: BoxDecoration(
                          color: on
                              ? ColorConst.primary.withValues(alpha: 0.12)
                              : const Color(0xFFF0F0F0),
                          borderRadius: BorderRadius.circular(size(8)),
                        ),
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: size(12),
                            fontWeight: FontWeight.w600,
                            color: on ? ColorConst.primary : ColorConst.grey,
                            fontFamily: 'Urbanist',
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

            // Pending-review note after an edit or new creation
            if (kupan.isVerified != true &&
                kupan.isCancelled != true &&
                kupan.isPaused != true) ...[
              SizedBox(height: size(14)),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(size(14)),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(size(12)),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.info_outline,
                            color: Color(0xFFB45309), size: 22),
                        SizedBox(width: size(8)),
                        Expanded(
                          child: Text(
                            'Coupon Approval Pending',
                            style: TextStyle(
                              fontSize: size(14.5),
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF92400E),
                              fontFamily: 'Urbanist',
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: size(8)),
                    Text(
                      'Your coupon has been submitted successfully and is currently awaiting review by the KUPAN admin team. Once approved, it will become visible to customers in the KUPAN app.',
                      style: TextStyle(
                        fontSize: size(12.5),
                        color: const Color(0xFF92400E),
                        fontFamily: 'Urbanist',
                        height: 1.4,
                      ),
                    ),
                    SizedBox(height: size(10)),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: size(10),
                        vertical: size(4),
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDE68A),
                        borderRadius: BorderRadius.circular(size(6)),
                      ),
                      child: Text(
                        'Status: Awaiting Kupan Approval',
                        style: TextStyle(
                          fontSize: size(11.5),
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF78350F),
                          fontFamily: 'Urbanist',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(size(16)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (kupan.isCancelled != true) ...[
                if (_scheduledRemoveAt != null && _remaining > Duration.zero)
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(horizontal: size(14), vertical: size(12)),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(size(12)),
                      border: Border.all(color: Colors.orange),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.timer_outlined, color: Colors.orange, size: 20),
                        SizedBox(width: size(8)),
                        Text(
                          '${_scheduledAction == 'cancel' ? 'Cancelling' : 'Pausing'} in ${_formatDuration(_remaining)}',
                          style: TextStyle(
                            color: const Color(0xFF92400E),
                            fontWeight: FontWeight.w700,
                            fontSize: size(14),
                            fontFamily: 'Urbanist',
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (kupan.isPaused != true)
                    Padding(
                      padding: EdgeInsets.only(bottom: size(8)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.info_outline_rounded, size: size(14), color: Colors.grey[600]),
                          SizedBox(width: size(5)),
                          Flexible(
                            child: Text(
                              (() {
                                final created = DateTime.tryParse(kupan.createdAt ?? '')?.toLocal();
                                if (created != null && DateTime.now().difference(created).inDays < 7) {
                                  final left = 7 - DateTime.now().difference(created).inDays;
                                  return 'Pause/Cancel available after 7 days ($left day(s) left)';
                                }
                                return 'Pause or cancel takes effect 6 hours after KUPAN approval';
                              })(),
                              style: TextStyle(
                                fontSize: size(11.5),
                                color: Colors.grey[600],
                                fontFamily: 'Urbanist',
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                  children: [
                    if (kupan.isPaused == true)
                      Expanded(
                        child: SizedBox(
                          height: size(46),
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              try {
                                final res = await http.post(
                                  Uri.parse('https://kupan-backend.vercel.app/api/v1/kupan/${kupan.id}/resume'),
                                );
                                if (res.statusCode == 200 && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Coupon resumed!'), backgroundColor: Colors.green),
                                  );
                                  Get.back(result: true);
                                }
                              } catch (_) {}
                            },
                            icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                            ),
                            label: const Text('Resume Coupon', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      )
                    else ...[
                      Expanded(
                        child: SizedBox(
                          height: size(46),
                          child: OutlinedButton.icon(
                            onPressed: _requestedAction != null
                                ? null
                                : () async {
                              final created = DateTime.tryParse(kupan.createdAt ?? '')?.toLocal();
                              if (created != null && DateTime.now().difference(created).inDays < 7) {
                                final left = 7 - DateTime.now().difference(created).inDays;
                                _showSevenDayPopup(left);
                                return;
                              }
                              final reasonCtrl = TextEditingController();
                              String? errorText;
                              final reason = await showDialog<String>(
                                context: context,
                                builder: (ctx) => StatefulBuilder(
                                  builder: (ctx, setDialogState) => Dialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(20))),
                                    backgroundColor: Colors.white,
                                    child: Padding(
                                      padding: EdgeInsets.all(size(22)),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: size(54),
                                            height: size(54),
                                            decoration: BoxDecoration(
                                              color: Colors.orange.withValues(alpha: 0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.pause_circle_filled_rounded, color: Colors.orange, size: 30),
                                          ),
                                          SizedBox(height: size(14)),
                                          Text(
                                            'Pause This Coupon?',
                                            style: TextStyle(fontSize: size(17), fontWeight: FontWeight.w700, fontFamily: 'Urbanist', color: _dark),
                                          ),
                                          SizedBox(height: size(8)),
                                          Text(
                                            'Send a pause request to the KUPAN team. Once accepted, this coupon will be paused after 6 hours, and you can resume it anytime.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: size(13), height: 1.45, color: Colors.grey[700], fontFamily: 'Urbanist'),
                                          ),
                                          SizedBox(height: size(14)),
                                          TextField(
                                            controller: reasonCtrl,
                                            maxLines: 2,
                                            onChanged: (_) {
                                              if (errorText != null) {
                                                setDialogState(() => errorText = null);
                                              }
                                            },
                                            decoration: InputDecoration(
                                              labelText: 'Reason (Required)',
                                              hintText: 'e.g. Out of stock, store closed...',
                                              errorText: errorText,
                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(size(10))),
                                              contentPadding: EdgeInsets.symmetric(horizontal: size(12), vertical: size(10)),
                                            ),
                                          ),
                                          SizedBox(height: size(18)),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton(
                                                  onPressed: () => Navigator.pop(ctx, null),
                                                  style: OutlinedButton.styleFrom(
                                                    padding: EdgeInsets.symmetric(vertical: size(12)),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                                                  ),
                                                  child: const Text('Cancel', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
                                                ),
                                              ),
                                              SizedBox(width: size(10)),
                                              Expanded(
                                                child: ElevatedButton(
                                                  onPressed: () {
                                                    if (reasonCtrl.text.trim().isEmpty) {
                                                      setDialogState(() => errorText = 'Reason is required');
                                                      return;
                                                    }
                                                    Navigator.pop(ctx, reasonCtrl.text.trim());
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.orange,
                                                    padding: EdgeInsets.symmetric(vertical: size(12)),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                                                  ),
                                                  child: const Text('Send Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                              if (reason == null || reason.isEmpty) return;
                              try {
                                final res = await http.post(
                                  Uri.parse('https://kupan-backend.vercel.app/api/v1/kupan/${kupan.id}/request-action'),
                                  headers: {'Content-Type': 'application/json'},
                                  body: jsonEncode({'action': 'pause', 'reason': reason}),
                                );
                                if (res.statusCode == 200 && context.mounted) {
                                  setState(() => _requestedAction = 'pause_requested');
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Pause request sent to KUPAN Admin!'), backgroundColor: Colors.orange),
                                  );
                                } else if (context.mounted) {
                                  final msg = jsonDecode(res.body)['message'] ?? 'Request failed';
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(msg.toString()), backgroundColor: Colors.red),
                                  );
                                }
                              } catch (_) {}
                            },
                            icon: Icon(
                              Icons.pause_circle_outline,
                              color: _requestedAction == 'pause_requested' ? Colors.grey : Colors.orange,
                              size: 18,
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: _requestedAction == 'pause_requested' ? Colors.grey.shade100 : null,
                              side: BorderSide(
                                color: _requestedAction == 'pause_requested' ? Colors.grey.shade400 : Colors.orange,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                            ),
                            label: Text(
                              _requestedAction == 'pause_requested' ? 'Request Sent' : 'Pause',
                              style: TextStyle(
                                color: _requestedAction == 'pause_requested' ? Colors.grey.shade600 : Colors.orange,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: size(10)),
                      Expanded(
                        child: SizedBox(
                          height: size(46),
                          child: OutlinedButton.icon(
                            onPressed: _requestedAction != null
                                ? null
                                : () async {
                              final created = DateTime.tryParse(kupan.createdAt ?? '')?.toLocal();
                              if (created != null && DateTime.now().difference(created).inDays < 7) {
                                final left = 7 - DateTime.now().difference(created).inDays;
                                _showSevenDayPopup(left);
                                return;
                              }
                              final reasonCtrl = TextEditingController();
                              String? errorText;
                              final reason = await showDialog<String>(
                                context: context,
                                builder: (ctx) => StatefulBuilder(
                                  builder: (ctx, setDialogState) => Dialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(20))),
                                    backgroundColor: Colors.white,
                                    child: Padding(
                                      padding: EdgeInsets.all(size(22)),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: size(54),
                                            height: size(54),
                                            decoration: BoxDecoration(
                                              color: Colors.red.withValues(alpha: 0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.cancel_rounded, color: Colors.red, size: 30),
                                          ),
                                          SizedBox(height: size(14)),
                                          Text(
                                            'Cancel This Coupon?',
                                            style: TextStyle(fontSize: size(17), fontWeight: FontWeight.w700, fontFamily: 'Urbanist', color: _dark),
                                          ),
                                          SizedBox(height: size(8)),
                                          Text(
                                            'Send a permanent cancel request to the KUPAN team. Once accepted, this coupon will be cancelled after 6 hours and cannot be resumed.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(fontSize: size(13), height: 1.45, color: Colors.grey[700], fontFamily: 'Urbanist'),
                                          ),
                                          SizedBox(height: size(14)),
                                          TextField(
                                            controller: reasonCtrl,
                                            maxLines: 2,
                                            onChanged: (_) {
                                              if (errorText != null) {
                                                setDialogState(() => errorText = null);
                                              }
                                            },
                                            decoration: InputDecoration(
                                              labelText: 'Reason (Required)',
                                              hintText: 'e.g. Discontinuing offer, store closed...',
                                              errorText: errorText,
                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(size(10))),
                                              contentPadding: EdgeInsets.symmetric(horizontal: size(12), vertical: size(10)),
                                            ),
                                          ),
                                          SizedBox(height: size(18)),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton(
                                                  onPressed: () => Navigator.pop(ctx, null),
                                                  style: OutlinedButton.styleFrom(
                                                    padding: EdgeInsets.symmetric(vertical: size(12)),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                                                  ),
                                                  child: const Text('Keep It', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
                                                ),
                                              ),
                                              SizedBox(width: size(10)),
                                              Expanded(
                                                child: ElevatedButton(
                                                  onPressed: () {
                                                    if (reasonCtrl.text.trim().isEmpty) {
                                                      setDialogState(() => errorText = 'Reason is required');
                                                      return;
                                                    }
                                                    Navigator.pop(ctx, reasonCtrl.text.trim());
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.red,
                                                    padding: EdgeInsets.symmetric(vertical: size(12)),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                                                  ),
                                                  child: const Text('Send Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                              if (reason == null || reason.isEmpty) return;
                              try {
                                final res = await http.post(
                                  Uri.parse('https://kupan-backend.vercel.app/api/v1/kupan/${kupan.id}/request-action'),
                                  headers: {'Content-Type': 'application/json'},
                                  body: jsonEncode({'action': 'cancel', 'reason': reason}),
                                );
                                if (res.statusCode == 200 && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Cancel request sent to KUPAN Admin!'), backgroundColor: Colors.red),
                                  );
                                }
                              } catch (_) {}
                            },
                            icon: const Icon(Icons.cancel_outlined, color: Colors.red, size: 18),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size(12))),
                            ),
                            label: const Text('Cancel', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                ],
                SizedBox(height: size(10)),
              ],
              SizedBox(
                width: double.infinity,
                height: size(52),
                child: ElevatedButton.icon(
                  onPressed: _onEdit,
                  icon: const Icon(Icons.edit, color: Colors.white, size: 20),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _dark,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(size(12)),
                    ),
                  ),
                  label: Text(
                    'Edit Coupon',
                    style: TextStyle(
                      fontSize: size(15),
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      fontFamily: 'Urbanist',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
        color: const Color(0xFFEDEDED),
        child: const Icon(Icons.image_outlined, color: Color(0xFFBDBDBD)),
      );

  Widget _pill(String label, Color color) => Container(
        padding: EdgeInsets.symmetric(horizontal: size(10), vertical: size(5)),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size(20)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: size(12),
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontFamily: 'Urbanist',
          ),
        ),
      );

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(size(16)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size(14)),
          border: Border.all(color: const Color(0x1A1A1A1A)),
        ),
        child: child,
      );

  Widget _infoRow(IconData icon, String label, String value) => Padding(
        padding: EdgeInsets.symmetric(vertical: size(6)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: size(18), color: ColorConst.grey),
            SizedBox(width: size(10)),
            Text(
              '$label: ',
              style: TextStyle(
                fontSize: size(13.5),
                fontWeight: FontWeight.w600,
                color: ColorConst.grey,
                fontFamily: 'Urbanist',
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: size(13.5),
                  fontWeight: FontWeight.w600,
                  color: _dark,
                  fontFamily: 'Urbanist',
                ),
              ),
            ),
          ],
        ),
      );
}

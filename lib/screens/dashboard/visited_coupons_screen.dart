import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../../const/color_const.dart';
import '../../utils/utils.dart';

class VisitedCouponsScreen extends StatefulWidget {
  final String vendorId;
  const VisitedCouponsScreen({super.key, required this.vendorId});

  @override
  State<VisitedCouponsScreen> createState() => _VisitedCouponsScreenState();
}

class _VisitedCouponsScreenState extends State<VisitedCouponsScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _kupans = [];

  @override
  void initState() {
    super.initState();
    _fetchVisits();
  }

  Future<void> _fetchVisits() async {
    try {
      final res = await http.get(
        Uri.parse('https://kupan-backend.vercel.app/api/v1/kupan/vendor/${widget.vendorId}/visits'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'];
        final list = (data?['kupans'] as List?) ?? [];
        if (mounted) {
          setState(() {
            _kupans = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A1A),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Get.back(),
        ),
        title: Text(
          'Visited Coupons',
          style: TextStyle(
            color: Colors.white,
            fontSize: size(17),
            fontWeight: FontWeight.w700,
            fontFamily: 'Urbanist',
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF10B981)))
          : _kupans.isEmpty
              ? Center(
                  child: Text(
                    'No coupons found',
                    style: TextStyle(
                      fontSize: size(14),
                      color: ColorConst.grey,
                      fontFamily: 'Urbanist',
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchVisits,
                  child: ListView.separated(
                    padding: EdgeInsets.all(size(16)),
                    itemCount: _kupans.length,
                    separatorBuilder: (_, __) => SizedBox(height: size(10)),
                    itemBuilder: (context, index) {
                      final item = _kupans[index];
                      final title = (item['title'] ?? 'Coupon').toString();
                      final visits = item['visitCount'] ?? 0;
                      return Container(
                        padding: EdgeInsets.symmetric(horizontal: size(16), vertical: size(14)),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(size(14)),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: size(15),
                                  fontWeight: FontWeight.w700,
                                  color: ColorConst.dark,
                                  fontFamily: 'Urbanist',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: size(12), vertical: size(5)),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(size(20)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.visibility_outlined, size: size(14), color: const Color(0xFF10B981)),
                                  SizedBox(width: size(5)),
                                  Text(
                                    '$visits',
                                    style: TextStyle(
                                      fontSize: size(13.5),
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF10B981),
                                      fontFamily: 'Urbanist',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

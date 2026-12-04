import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/student_data_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_bar.dart';

class FeeStatsScreen extends StatefulWidget {
  const FeeStatsScreen({super.key});

  @override
  State<FeeStatsScreen> createState() => _FeeStatsScreenState();
}

class _FeeStatsScreenState extends State<FeeStatsScreen> {
  static const navy = AppTheme.navy;
  static const border = AppTheme.outline;

  StudentProfile? student;
  List<Map<String, dynamic>> payments = [];
  bool loading = true;
  bool examTab = false;
  int _selectedSemester = 1;
  String error = '';
  RealtimeChannel? channel;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        loading = student == null;
        error = '';
      });
    }
    try {
      final profile = await StudentDataService.currentStudent();
      final rows = await StudentDataService.feePaymentsThroughSemester(profile);
      if (!mounted) return;
      setState(() {
        final previousSemester = student?.semester.clamp(1, 8).toInt();
        final currentSemester = profile.semester.clamp(1, 8).toInt();
        if (previousSemester == null ||
            (_selectedSemester == previousSemester &&
                previousSemester != currentSemester)) {
          _selectedSemester = currentSemester;
        } else {
          _selectedSemester =
              _selectedSemester.clamp(1, currentSemester).toInt();
        }
        student = profile;
        payments = rows;
        loading = false;
      });
      if (channel == null) {
        channel = Supabase.instance.client
            .channel('student-fee-stats-' + profile.id)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'fee_payments',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'student_id',
                value: profile.id,
              ),
              callback: (_) => _refresh(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'students',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: profile.id,
              ),
              callback: (_) => _load(),
            )
            .subscribe();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    final profile = student;
    if (profile == null) return;
    try {
      final rows = await StudentDataService.feePaymentsThroughSemester(profile);
      if (mounted) setState(() => payments = rows);
    } catch (_) {}
  }

  @override
  void dispose() {
    if (channel != null) Supabase.instance.client.removeChannel(channel!);
    super.dispose();
  }

  String _field(Map<String, dynamic> row, String key, [String fallback = '']) {
    final value = row[key];
    return value == null || value.toString().trim().isEmpty
        ? fallback
        : value.toString().trim();
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '')) ?? 0;
  }

  String _money(double amount) {
    final shown = amount == amount.roundToDouble()
        ? amount.toInt().toString()
        : amount.toStringAsFixed(2);
    return '₹' + shown;
  }

  List<Map<String, dynamic>> get _coursePayments => payments
      .where((p) => _field(p, 'fee_type').toLowerCase() == 'course fee')
      .toList();

  List<Map<String, dynamic>> get _examPayments => payments
      .where((p) => _field(p, 'fee_type').toLowerCase().contains('exam'))
      .toList();

  double _sum(List<Map<String, dynamic>> list) =>
      list.fold(0, (sum, row) => sum + _number(row['amount']));

  int get _currentSemester => (student?.semester ?? 1).clamp(1, 8).toInt();

  double? _courseTotalForSemester(int semester) {
    final profile = student;
    if (profile == null || semester < 1 || semester > 8) return null;
    final values = profile.feeStructure['total'];
    dynamic value;
    if (values is List && semester - 1 < values.length) {
      value = values[semester - 1];
    } else if (values is Map) {
      value = values[semester.toString()] ?? values[semester];
    }
    return value == null || value.toString().trim().isEmpty
        ? null
        : _number(value);
  }

  Widget _semesterSummary(
    int semester,
    bool course,
    List<Map<String, dynamic>> semesterRows,
  ) {
    final paid = _sum(semesterRows);
    final total = course ? _courseTotalForSemester(semester) : null;
    final balance =
        total == null ? null : (total - paid).clamp(0, double.infinity);

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Semester $semester',
                  style: const TextStyle(
                    color: navy,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${semesterRows.length} ${semesterRows.length == 1 ? 'payment' : 'payments'}',
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (course)
            Row(
              children: [
                _stat('SEM FEE', total == null ? '—' : _money(total), navy),
                const SizedBox(width: 8),
                _stat('PAID', _money(paid), AppTheme.green),
                const SizedBox(width: 8),
                _stat(
                  'BALANCE',
                  balance == null ? '—' : _money(balance.toDouble()),
                  AppTheme.red,
                ),
              ],
            )
          else
            Row(
              children: [
                _stat('EXAM FEE PAID', _money(paid), AppTheme.green),
                const SizedBox(width: 8),
                _stat('PAYMENTS', semesterRows.length.toString(), navy),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => Expanded(
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F8FB),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppTheme.muted,
                      fontSize: 8,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: TextStyle(
                        color: color,
                        fontSize: 14,
                        fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );

  Widget _payment(Map<String, dynamic> row) {
    final dateValue = _field(row, 'payment_date');
    final date = DateTime.tryParse(dateValue);
    final dateText = date == null
        ? dateValue
        : date.day.toString().padLeft(2, '0') +
            '/' +
            date.month.toString().padLeft(2, '0') +
            '/' +
            date.year.toString();
    final details = [
      _field(row, 'fee_type'),
      dateText,
      _field(row, 'payment_type'),
    ].where((value) => value.isNotEmpty).join('  ·  ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border)),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: const Color(0xFFEAF8F0),
                borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.check_rounded,
                color: AppTheme.green, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_field(row, 'receipt_no', 'Fee Payment'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: navy,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppTheme.muted,
                        fontSize: 9,
                        height: 1.4,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(_money(_number(row['amount'])),
              style: const TextStyle(
                  color: navy, fontSize: 13, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _semesterSection(
      int semester, bool course, List<Map<String, dynamic>> rows) {
    final semesterRows =
        rows.where((row) => _number(row['fee_semester']) == semester).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _semesterSummary(semester, course, semesterRows),
        if (semesterRows.isEmpty)
          _empty(course
              ? 'No course fee payments are recorded for Semester $semester.'
              : 'No exam fee payments are recorded for Semester $semester.')
        else
          ...semesterRows.map(_payment),
        const SizedBox(height: 9),
      ],
    );
  }

  Widget _semesterNavigator() {
    final canGoBack = _selectedSemester > 1;
    final canGoForward = _selectedSemester < _currentSemester;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          _semesterArrow(
            icon: Icons.arrow_back_ios_new_rounded,
            enabled: canGoBack,
            onPressed: () => setState(() => _selectedSemester--),
          ),
          Expanded(
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Container(
                  key: ValueKey(_selectedSemester),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppTheme.softPurple,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    'Semester $_selectedSemester',
                    style: const TextStyle(
                      color: navy,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Text(
            '$_selectedSemester / $_currentSemester',
            style: const TextStyle(
              color: AppTheme.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          _semesterArrow(
            icon: Icons.arrow_forward_ios_rounded,
            enabled: canGoForward,
            onPressed: () => setState(() => _selectedSemester++),
          ),
        ],
      ),
    );
  }

  Widget _semesterArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 16),
      color: navy,
      disabledColor: AppTheme.muted.withValues(alpha: .35),
      tooltip: icon == Icons.arrow_back_ios_new_rounded
          ? 'Previous semester'
          : 'Next semester',
      constraints: const BoxConstraints.tightFor(width: 38, height: 38),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: enabled ? AppTheme.softPurple : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
    );
  }

  Widget _empty(String message) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 20),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: border)),
        child: Row(children: [
          const Icon(Icons.receipt_long_outlined,
              color: AppTheme.muted, size: 22),
          const SizedBox(width: 11),
          Expanded(
              child: Text(message,
                  style: const TextStyle(
                      color: AppTheme.muted,
                      fontSize: 11,
                      height: 1.45,
                      fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final course = !examTab;
    final rows = course ? _coursePayments : _examPayments;
    final profile = student;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: const RoyalAppBar(title: 'Fee Stats'),
      body: RefreshIndicator(
        color: navy,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
          children: [
            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [AppTheme.navyDark, AppTheme.navy],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(21),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x26082B6F),
                      blurRadius: 18,
                      offset: Offset(0, 7))
                ],
              ),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(15)),
                  child: const Icon(Icons.account_balance_wallet_rounded,
                      color: Colors.white, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Your Fee Overview',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(
                      profile == null
                          ? 'Course and exam payments'
                          : '${profile.course} · Fees through Semester $_currentSemester',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0xFFDCE5F6),
                          fontSize: 10,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                )),
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: border)),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: false,
                      label: Text('Course Fee'),
                      icon: Icon(Icons.school_rounded)),
                  ButtonSegment(
                      value: true,
                      label: Text('Exam Fee'),
                      icon: Icon(Icons.assignment_rounded)),
                ],
                selected: {examTab},
                onSelectionChanged: (value) =>
                    setState(() => examTab = value.first),
                style: ButtonStyle(
                  textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? Colors.white
                        : navy,
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? navy
                        : Colors.white,
                  ),
                  side: const WidgetStatePropertyAll(BorderSide(color: border)),
                ),
              ),
            ),
            const SizedBox(height: 17),
            if (error.isNotEmpty) ...[
              _empty(error),
              const SizedBox(height: 12)
            ],
            if (loading)
              const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: CircularProgressIndicator(color: navy)))
            else ...[
              _semesterNavigator(),
              _semesterSection(_selectedSemester, course, rows),
            ],
          ],
        ),
      ),
      bottomNavigationBar: const BottomNav(currentIndex: 0),
    );
  }
}

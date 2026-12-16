import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' as intl;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const DebtTrackerApp());
}

// لوحة الألوان المعتمدة
class AppColors {
  static const Color primaryBlue = Color(0xFF136CFC);
  static const Color darkBlue = Color(0xFF152641);
  static const Color limeGreen = Color(0xFFC3F84A);
  static const Color lightBlueBg = Color(0xFFE8F4FC);
  static const Color white = Color(0xFFFFFFFF);
  static const Color debtRed = Color(0xFFEF4444);
  static const Color textMuted = Color(0xFF64748B);
}

// نموذج المعاملة المالية
class TransactionItem {
  final String id;
  final String type; // 'debt' أو 'payment'
  final double amount;
  final String currency; // 'IQD' أو 'USD'
  final String note;
  final DateTime date;

  TransactionItem({
    required this.id,
    required this.type,
    required this.amount,
    required this.currency,
    required this.note,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'amount': amount,
        'currency': currency,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory TransactionItem.fromJson(Map<String, dynamic> json) => TransactionItem(
        id: json['id'],
        type: json['type'],
        amount: (json['amount'] as num).toDouble(),
        currency: json['currency'],
        note: json['note'] ?? '',
        date: DateTime.parse(json['date']),
      );
}

// نموذج العميل
class Customer {
  final String id;
  String name;
  String phone;
  List<TransactionItem> transactions;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    required this.transactions,
  });

  double get netIqd {
    double total = 0;
    for (var t in transactions.where((e) => e.currency == 'IQD')) {
      total += t.type == 'debt' ? t.amount : -t.amount;
    }
    return total;
  }

  double get netUsd {
    double total = 0;
    for (var t in transactions.where((e) => e.currency == 'USD')) {
      total += t.type == 'debt' ? t.amount : -t.amount;
    }
    return total;
  }

  double get paymentRatio {
    double totalDebt = 0;
    double totalPaid = 0;
    for (var t in transactions) {
      // توحيد تقريبي للنسبة البصرية فقط
      double val = t.currency == 'USD' ? t.amount * 1500 : t.amount;
      if (t.type == 'debt') totalDebt += val;
      if (t.type == 'payment') totalPaid += val;
    }
    if (totalDebt == 0) return 1.0;
    return (totalPaid / totalDebt).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'transactions': transactions.map((e) => e.toJson()).toList(),
      };

  factory Customer.fromJson(Map<String, dynamic> json) => Customer(
        id: json['id'],
        name: json['name'],
        phone: json['phone'] ?? '',
        transactions: (json['transactions'] as List)
            .map((e) => TransactionItem.fromJson(e))
            .toList(),
      );
}

String formatMoney(double amount, String currency) {
  final formatter = intl.NumberFormat('#,###.##');
  String formatted = formatter.format(amount.abs());
  return currency == 'IQD' ? '$formatted د.ع' : '\$ $formatted';
}

class DebtTrackerApp extends StatelessWidget {
  const DebtTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'دفتر الديون',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'IQ'),
      supportedLocales: const [Locale('ar', 'IQ')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.lightBlueBg,
        primaryColor: AppColors.primaryBlue,
        textTheme: GoogleFonts.cairoTextTheme(),
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primaryBlue),
        useMaterial3: true,
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  List<Customer> _customers = [];
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'indebted', 'settled'

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString('customers_data');
    if (data != null) {
      final List decoded = jsonDecode(data);
      setState(() {
        _customers = decoded.map((e) => Customer.fromJson(e)).toList();
      });
    }
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    final String encoded =
        jsonEncode(_customers.map((e) => e.toJson()).toList());
    await prefs.setString('customers_data', encoded);
  }

  double get totalAllIqd =>
      _customers.fold(0, (sum, c) => sum + (c.netIqd > 0 ? c.netIqd : 0));

  double get totalAllUsd =>
      _customers.fold(0, (sum, c) => sum + (c.netUsd > 0 ? c.netUsd : 0));

  void _addCustomerDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedCurrency = 'IQD';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('إضافة عميل جديد',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkBlue)),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم العميل *',
                    filled: true,
                    fillColor: AppColors.lightBlueBg,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'رقم الهاتف (اختياري)',
                    filled: true,
                    fillColor: AppColors.lightBlueBg,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('دين افتتاحي (اختياري):',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.darkBlue)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: 'المبلغ',
                          filled: true,
                          fillColor: AppColors.lightBlueBg,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setModalState(() => selectedCurrency =
                            selectedCurrency == 'IQD' ? 'USD' : 'IQD'),
                        child: Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: AppColors.darkBlue,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            selectedCurrency == 'IQD' ? 'د.ع' : '\$ دولار',
                            style: const TextStyle(
                                color: AppColors.limeGreen,
                                fontWeight: FontWeight.bold,
                                fontSize: 16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    hintText: 'ملاحظة أو تفاصيل (مثلاً: بضاعة، وصل رقم...)',
                    filled: true,
                    fillColor: AppColors.lightBlueBg,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () {
                      if (nameCtrl.text.trim().isEmpty) return;
                      List<TransactionItem> initialTx = [];
                      double? initAmount = double.tryParse(amountCtrl.text);
                      if (initAmount != null && initAmount > 0) {
                        initialTx.add(TransactionItem(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          type: 'debt',
                          amount: initAmount,
                          currency: selectedCurrency,
                          note: noteCtrl.text.trim().isEmpty
                              ? 'دين افتتاحي'
                              : noteCtrl.text.trim(),
                          date: DateTime.now(),
                        ));
                      }
                      setState(() {
                        _customers.insert(
                          0,
                          Customer(
                            id: DateTime.now().millisecondsSinceEpoch.toString(),
                            name: nameCtrl.text.trim(),
                            phone: phoneCtrl.text.trim(),
                            transactions: initialTx,
                          ),
                        );
                      });
                      _saveData();
                      Navigator.pop(context);
                    },
                    child: const Text('حفظ العميل',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      _buildHomeScreen(),
      _buildHistoryScreen(),
      _buildBackupScreen(),
    ];

    return Scaffold(
      body: screens[_selectedIndex],
      bottomNavigationBar: Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.darkBlue.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, 8),
            )
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BottomNavigationBar(
            currentIndex: _selectedIndex,
            onTap: (idx) => setState(() => _selectedIndex = idx),
            backgroundColor: AppColors.white,
            selectedItemColor: AppColors.primaryBlue,
            unselectedItemColor: AppColors.textMuted,
            showUnselectedLabels: true,
            type: BottomNavigationBarType.fixed,
            items: const [
              BottomNavigationBarItem(
                  icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.history_rounded), label: 'السجل العام'),
              BottomNavigationBarItem(
                  icon: Icon(Icons.cloud_sync_rounded), label: 'النسخ الاحتياطي'),
            ],
          ),
        ),
      ),
    );
  }

  // 1. الشاشة الرئيسية (مطابقة لأسلوب المرجع البصري)
  Widget _buildHomeScreen() {
    List<Customer> filtered = _customers.where((c) {
      bool matchesSearch = c.name.contains(_searchQuery) ||
          c.phone.contains(_searchQuery);
      if (_filterType == 'indebted') {
        return matchesSearch && (c.netIqd > 0 || c.netUsd > 0);
      } else if (_filterType == 'settled') {
        return matchesSearch && (c.netIqd <= 0 && c.netUsd <= 0);
      }
      return matchesSearch;
    }).toList();

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // الخلفية الزرقاء المتدرجة العلوية
              Container(
                height: 210,
                padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primaryBlue, AppColors.darkBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(32)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('أهلاً بك، ويام 👋',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 14)),
                        const SizedBox(height: 4),
                        const Text('دفتر ديون العملاء',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_customers.length} عميل',
                        style: const TextStyle(
                            color: AppColors.limeGreen,
                            fontWeight: FontWeight.bold),
                      ),
                    )
                  ],
                ),
              ),
              // بطاقة الرصيد العائمة (Floating Balance Card)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 130, 20, 0),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.darkBlue.withOpacity(0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('إجمالي الديون المطلوبة',
                                style: TextStyle(
                                    color: AppColors.textMuted, fontSize: 13)),
                            const SizedBox(height: 6),
                            Text(
                              formatMoney(totalAllIqd, 'IQD'),
                              style: const TextStyle(
                                  color: AppColors.darkBlue,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold),
                            ),
                            Text(
                              formatMoney(totalAllUsd, 'USD'),
                              style: const TextStyle(
                                  color: AppColors.primaryBlue,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: _addCustomerDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text('عميل جديد',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // شريط البحث والفلترة
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم العميل أو رقم الهاتف...',
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: AppColors.primaryBlue),
                    filled: true,
                    fillColor: AppColors.white,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _filterChip('الكل', 'all'),
                    const SizedBox(width: 8),
                    _filterChip('عليهم دين', 'indebted'),
                    const SizedBox(width: 8),
                    _filterChip('مسددين', 'settled'),
                  ],
                ),
              ],
            ),
          ),
        ),
        // قائمة العملاء
        filtered.isEmpty
            ? SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(Icons.people_outline_rounded,
                          size: 64,
                          color: AppColors.primaryBlue.withOpacity(0.4)),
                      const SizedBox(height: 12),
                      const Text('لا يوجد عملاء لعرضهم حالياً',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 16)),
                    ],
                  ),
                ),
              )
            : SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final customer = filtered[index];
                    return _buildCustomerCard(customer);
                  },
                  childCount: filtered.length,
                ),
              ),
        const SliverToBoxAdapter(child: SizedBox(height: 80)),
      ],
    );
  }

  Widget _filterChip(String label, String value) {
    bool isSelected = _filterType == value;
    return GestureDetector(
      onTap: () => setState(() => _filterType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.darkBlue : AppColors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.limeGreen : AppColors.darkBlue,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildCustomerCard(Customer customer) {
    bool hasDebt = customer.netIqd > 0 || customer.netUsd > 0;
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CustomerDetailScreen(
              customer: customer,
              onUpdate: () {
                setState(() {});
                _saveData();
              },
              onDeleteCustomer: () {
                setState(() => _customers.remove(customer));
                _saveData();
              },
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.darkBlue.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: hasDebt
                    ? AppColors.primaryBlue.withOpacity(0.1)
                    : AppColors.limeGreen.withOpacity(0.4),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Text(
                customer.name.isNotEmpty ? customer.name[0] : '؟',
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkBlue),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(customer.name,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.darkBlue)),
                  const SizedBox(height: 4),
                  Text(
                    customer.transactions.isEmpty
                        ? 'لا توجد حركات مسجلة'
                        : 'آخر حركة: ${intl.DateFormat('yyyy/MM/dd').format(customer.transactions.first.date)}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (customer.netIqd != 0)
                  Text(
                    formatMoney(customer.netIqd, 'IQD'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: customer.netIqd > 0
                          ? AppColors.debtRed
                          : Colors.green[700],
                    ),
                  ),
                if (customer.netUsd != 0)
                  Text(
                    formatMoney(customer.netUsd, 'USD'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: customer.netUsd > 0
                          ? AppColors.primaryBlue
                          : Colors.green[700],
                    ),
                  ),
                if (customer.netIqd == 0 && customer.netUsd == 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.limeGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text('خالص',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.darkBlue)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // 2. شاشة السجل العام (Recent Activity)
  Widget _buildHistoryScreen() {
    List> allTx = [];
    for (var c in _customers) {
      for (var t in c.transactions) {
        allTx.add({'customer': c.name, 'tx': t});
      }
    }
    allTx.sort((a, b) =>
        (b['tx'] as TransactionItem).date.compareTo((a['tx'] as TransactionItem).date));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('سجل الحركات الأخير',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkBlue)),
            const SizedBox(height: 16),
            Expanded(
              child: allTx.isEmpty
                  ? const Center(
                      child: Text('لا توجد حركات مالية مسجلة بعد',
                          style: TextStyle(color: AppColors.textMuted)))
                  : ListView.builder(
                      itemCount: allTx.length,
                      itemBuilder: (context, idx) {
                        final String cName = allTx[idx]['customer'];
                        final TransactionItem tx = allTx[idx]['tx'];
                        bool isDebt = tx.type == 'debt';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isDebt
                                      ? AppColors.debtRed.withOpacity(0.1)
                                      : AppColors.limeGreen.withOpacity(0.5),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  isDebt
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  color: isDebt
                                      ? AppColors.debtRed
                                      : AppColors.darkBlue,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(cName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.darkBlue)),
                                    Text(
                                      '${tx.note} • ${intl.DateFormat('yyyy/MM/dd - hh:mm a').format(tx.date)}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isDebt
                                      ? AppColors.debtRed.withOpacity(0.1)
                                      : AppColors.limeGreen,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  formatMoney(tx.amount, tx.currency),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: isDebt
                                        ? AppColors.debtRed
                                        : AppColors.darkBlue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            )
          ],
        ),
      ),
    );
  }

  // 3. شاشة النسخ الاحتياطي
  Widget _buildBackupScreen() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('النسخ الاحتياطي وحفظ البيانات',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkBlue)),
            const SizedBox(height: 12),
            const Text(
              'جميع بياناتك محفوظة بأمان على ذاكرة هاتفك بدون إنترنت. يمكنك نسخ كود البيانات الاحتياطي وحفظه في الملاحظات أو واتساب.',
              style: TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.darkBlue,
                  foregroundColor: AppColors.limeGreen,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  final data =
                      jsonEncode(_customers.map((e) => e.toJson()).toList());
                  Clipboard.setData(ClipboardData(text: data));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('تم نسخ النسخة الاحتياطية للحافظة بنجاح!')),
                  );
                },
                icon: const Icon(Icons.copy_all_rounded),
                label: const Text('نسخ نسخة احتياطية كاملة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryBlue,
                  side: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  final ctrl = TextEditingController();
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('استعادة البيانات'),
                      content: TextField(
                        controller: ctrl,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            hintText: 'ألصق كود النسخة الاحتياطية هنا...'),
                      ),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء')),
                        ElevatedButton(
                          onPressed: () {
                            try {
                              final List decoded = jsonDecode(ctrl.text.trim());
                              setState(() {
                                _customers = decoded
                                    .map((e) => Customer.fromJson(e))
                                    .toList();
                              });
                              _saveData();
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('تمت استعادة البيانات بنجاح!')),
                              );
                            } catch (e) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('كود النسخة غير صالح!')),
                              );
                            }
                          },
                          child: const Text('استعادة'),
                        )
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.restore_rounded),
                label: const Text('استعادة من نسخة احتياطية',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// شاشة تفاصيل العميل (مطابقة للشاشة الوسطى في التصميم المرجعي)
class CustomerDetailScreen extends StatefulWidget {
  final Customer customer;
  final VoidCallback onUpdate;
  final VoidCallback onDeleteCustomer;

  const CustomerDetailScreen({
    super.key,
    required this.customer,
    required this.onUpdate,
    required this.onDeleteCustomer,
  });

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  void _addTransactionModal(String type) {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedCurrency = 'IQD';
    DateTime selectedDate = DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                type == 'debt' ? 'إضافة دين جديد' : 'تسجيل تسديد دفعة',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: type == 'debt' ? AppColors.debtRed : AppColors.darkBlue,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'المبلغ *',
                        filled: true,
                        fillColor: AppColors.lightBlueBg,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setModalState(() => selectedCurrency =
                          selectedCurrency == 'IQD' ? 'USD' : 'IQD'),
                      child: Container(
                        height: 58,
                        decoration: BoxDecoration(
                          color: AppColors.darkBlue,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          selectedCurrency == 'IQD' ? 'د.ع' : '\$ دولار',
                          style: const TextStyle(
                              color: AppColors.limeGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: 'البيان / الملاحظة',
                  filled: true,
                  fillColor: AppColors.lightBlueBg,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: AppColors.lightBlueBg,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                leading: const Icon(Icons.calendar_today_rounded,
                    color: AppColors.primaryBlue),
                title: Text(
                    'التاريخ: ${intl.DateFormat('yyyy/MM/dd').format(selectedDate)}'),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setModalState(() => selectedDate = picked);
                  }
                },
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: type == 'debt'
                        ? AppColors.debtRed
                        : AppColors.limeGreen,
                    foregroundColor:
                        type == 'debt' ? Colors.white : AppColors.darkBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () {
                    double? val = double.tryParse(amountCtrl.text);
                    if (val == null || val <= 0) return;
                    setState(() {
                      widget.customer.transactions.insert(
                        0,
                        TransactionItem(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          type: type,
                          amount: val,
                          currency: selectedCurrency,
                          note: noteCtrl.text.trim().isEmpty
                              ? (type == 'debt' ? 'دين جديد' : 'تسديد دفعة')
                              : noteCtrl.text.trim(),
                          date: selectedDate,
                        ),
                      );
                    });
                    widget.onUpdate();
                    Navigator.pop(context);
                  },
                  child: const Text('تأكيد وحفظ',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  void _shareWhatsApp() async {
    String msg = 'مرحباً ${widget.customer.name}،\nكشف حسابك الحالي:\n'
        '• المتبقي بالدينار: ${formatMoney(widget.customer.netIqd, 'IQD')}\n'
        '• المتبقي بالدولار: ${formatMoney(widget.customer.netUsd, 'USD')}\n'
        'شكراً لتعاملكم معنا.';
    final url = Uri.parse(
        'https://wa.me/${widget.customer.phone}?text=${Uri.encodeComponent(msg)}');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // القسم العلوي الأزرق المتدرج مع المؤشر الدائري
          Container(
            padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primaryBlue, AppColors.darkBlue],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: Colors.white),
                    ),
                    Text(widget.customer.name,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold)),
                    Row(
                      children: [
                        IconButton(
                          onPressed: _shareWhatsApp,
                          icon: const Icon(Icons.share_rounded,
                              color: AppColors.limeGreen),
                        ),
                        IconButton(
                          onPressed: () {
                            widget.onDeleteCustomer();
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: Colors.redAccent),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // المؤشر الدائري لنسبة التسديد
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: CircularProgressIndicator(
                        value: widget.customer.paymentRatio,
                        strokeWidth: 10,
                        backgroundColor: Colors.white.withOpacity(0.15),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.limeGreen),
                      ),
                    ),
                    Column(
                      children: [
                        Text(
                          '${(widget.customer.paymentRatio * 100).toInt()}%',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold),
                        ),
                        const Text('نسبة التسديد',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // بطاقتا العملتين المتجاورتان
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            const Text('المتبقي بالدينار',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(
                              formatMoney(widget.customer.netIqd, 'IQD'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          children: [
                            const Text('المتبقي بالدولار',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(
                              formatMoney(widget.customer.netUsd, 'USD'),
                              style: const TextStyle(
                                  color: AppColors.limeGreen,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // أزرار إضافة دين وتسديد
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.debtRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () => _addTransactionModal('debt'),
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    label: const Text('إضافة دين',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.limeGreen,
                      foregroundColor: AppColors.darkBlue,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () => _addTransactionModal('payment'),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: const Text('تسجيل تسديد',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
          // سجل حركات العميل
          Expanded(
            child: widget.customer.transactions.isEmpty
                ? const Center(
                    child: Text('لا توجد حركات مسجلة لهذا العميل',
                        style: TextStyle(color: AppColors.textMuted)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: widget.customer.transactions.length,
                    itemBuilder: (context, idx) {
                      final tx = widget.customer.transactions[idx];
                      bool isDebt = tx.type == 'debt';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isDebt
                                    ? AppColors.debtRed.withOpacity(0.1)
                                    : AppColors.limeGreen.withOpacity(0.5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                isDebt
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                color: isDebt
                                    ? AppColors.debtRed
                                    : AppColors.darkBlue,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tx.note,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.darkBlue)),
                                  Text(
                                    intl.DateFormat('yyyy/MM/dd').format(tx.date),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatMoney(tx.amount, tx.currency),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: isDebt
                                    ? AppColors.debtRed
                                    : Colors.green[700],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 20, color: AppColors.textMuted),
                              onPressed: () {
                                setState(() {
                                  widget.customer.transactions.removeAt(idx);
                                });
                                widget.onUpdate();
                              },
                            )
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

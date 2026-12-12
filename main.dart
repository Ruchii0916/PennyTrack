import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

final money = NumberFormat.currency(locale: 'en_LK', symbol: 'Rs. ', decimalDigits: 2);
final notifications = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  await notifications.initialize(const InitializationSettings(android: android));
  await notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  runApp(const PennyTrackApp());
}

class Tx {
  Tx({required this.id, required this.title, required this.category, required this.amount,
    required this.income, required this.date});
  final String id, title, category;
  final double amount;
  final bool income;
  final DateTime date;
  Map<String, dynamic> toJson() => {'id':id,'title':title,'category':category,
    'amount':amount,'income':income,'date':date.toIso8601String()};
  factory Tx.fromJson(Map<String,dynamic> j) => Tx(id:j['id'],title:j['title'],
    category:j['category'],amount:(j['amount'] as num).toDouble(),
    income:j['income'],date:DateTime.parse(j['date']));
}

class Bill {
  Bill({required this.id, required this.title, required this.amount, required this.due});
  final String id, title;
  final double amount;
  final DateTime due;
  Map<String,dynamic> toJson()=>{'id':id,'title':title,'amount':amount,'due':due.toIso8601String()};
  factory Bill.fromJson(Map<String,dynamic> j)=>Bill(id:j['id'],title:j['title'],
    amount:(j['amount'] as num).toDouble(),due:DateTime.parse(j['due']));
}

class PennyTrackApp extends StatelessWidget {
  const PennyTrackApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PennyTrack', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3:true, brightness:Brightness.dark,
      scaffoldBackgroundColor:const Color(0xFF081426),
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF4B9FFF),brightness:Brightness.dark),
      cardTheme:const CardThemeData(color:Color(0xFF112744), elevation:0, margin:EdgeInsets.zero),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xFF172F4D),
        border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)),
    ),
    home: const FinanceHome(),
  );
}

class FinanceHome extends StatefulWidget {
  const FinanceHome({super.key});
  @override State<FinanceHome> createState()=>_FinanceHomeState();
}
class _FinanceHomeState extends State<FinanceHome> {
  int tab=0;
  List<Tx> txs=[];
  List<Bill> bills=[];
  double dailyLimit=1000, savingsGoal=50000, savings=0;
  bool loading=true;

  @override void initState(){super.initState();_load();}
  Future<void> _load() async {
    final p=await SharedPreferences.getInstance();
    setState((){
      txs=(jsonDecode(p.getString('txs')??'[]') as List).map((e)=>Tx.fromJson(e)).toList();
      bills=(jsonDecode(p.getString('bills')??'[]') as List).map((e)=>Bill.fromJson(e)).toList();
      dailyLimit=p.getDouble('limit')??1000;
      savingsGoal=p.getDouble('goal')??50000;
      savings=p.getDouble('savings')??0;
      loading=false;
    });
  }
  Future<void> _save() async {
    final p=await SharedPreferences.getInstance();
    await p.setString('txs',jsonEncode(txs.map((e)=>e.toJson()).toList()));
    await p.setString('bills',jsonEncode(bills.map((e)=>e.toJson()).toList()));
    await p.setDouble('limit',dailyLimit); await p.setDouble('goal',savingsGoal); await p.setDouble('savings',savings);
  }
  double get income=>txs.where((e)=>e.income).fold(0,(s,e)=>s+e.amount);
  double get expenses=>txs.where((e)=>!e.income).fold(0,(s,e)=>s+e.amount);
  double get balance=>income-expenses-savings;
  double get todaySpent=>txs.where((e)=>!e.income&&DateUtils.isSameDay(e.date,DateTime.now())).fold(0,(s,e)=>s+e.amount);
  Future<void> _addTx() async {
    final result=await showDialog<Tx>(context:context,builder:(_)=>const TxDialog());
    if(result!=null){setState(()=>txs.insert(0,result));await _save();}
  }
  Future<void> _addBill() async {
    final result=await showDialog<Bill>(context:context,builder:(_)=>const BillDialog());
    if(result==null)return;
    setState(()=>bills.add(result)); await _save();
    await _scheduleReminder(result);
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Expense saved. Reminder scheduled for one day before.')));
  }
  Future<void> _scheduleReminder(Bill b) async {
    final reminder=DateTime(b.due.year,b.due.month,b.due.day).subtract(const Duration(days:1)).add(const Duration(hours:9));
    if(reminder.isBefore(DateTime.now())) return;
    const details=NotificationDetails(android:AndroidNotificationDetails(
      'upcoming_expenses','Upcoming expenses',channelDescription:'Reminders for upcoming payments',
      importance:Importance.high,priority:Priority.high));
    await notifications.zonedSchedule(b.id.hashCode, 'Payment due tomorrow',
      '${b.title} · ${money.format(b.amount)}', tz.TZDateTime.from(reminder,tz.local), details,
      androidScheduleMode:AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:UILocalNotificationDateInterpretation.absoluteTime);
  }
  Future<void> _addSavings() async {
    final c=TextEditingController();
    final v=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Add to savings'),content:TextField(controller:c,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Amount (Rs.)')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,double.tryParse(c.text)),child:const Text('Save'))]));
    if(v!=null&&v>0){setState(()=>savings+=v);await _save();}
  }
  @override Widget build(BuildContext context){
    if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    final pages=[_dashboard(),_transactions(),_analytics(),_plans()];
    return Scaffold(
      appBar:AppBar(title:const Text('PennyTrack',style:TextStyle(fontWeight:FontWeight.w800,letterSpacing:.3)),
        actions:[IconButton(tooltip:'Add transaction',onPressed:_addTx,icon:const Icon(Icons.add_circle_outline))]),
      body:SafeArea(child:pages[tab]),
      floatingActionButton:tab==0||tab==1?FloatingActionButton.extended(onPressed:_addTx,icon:const Icon(Icons.add),label:const Text('Add transaction')):null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),
        destinations:const [
          NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Home'),
          NavigationDestination(icon:Icon(Icons.receipt_long_outlined),selectedIcon:Icon(Icons.receipt_long),label:'History'),
          NavigationDestination(icon:Icon(Icons.bar_chart_outlined),selectedIcon:Icon(Icons.bar_chart),label:'Analysis'),
          NavigationDestination(icon:Icon(Icons.event_note_outlined),selectedIcon:Icon(Icons.event_note),label:'Plans'),
        ]),
    );
  }
  Widget _dashboard()=>ListView(padding:const EdgeInsets.fromLTRB(16,8,16,100),children:[
    _balanceCard(),
    const SizedBox(height:14),
    Row(children:[Expanded(child:_stat('Income',income,const Color(0xFF56D6A0),Icons.south_west)),
      const SizedBox(width:10),Expanded(child:_stat('Expenses',expenses,const Color(0xFFFF8D9A),Icons.north_east))]),
    const SizedBox(height:14),
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text("Today's spending limit",style:TextStyle(color:Color(0xFFB9CBE0))),
      const SizedBox(height:8),Text('${money.format(todaySpent)} / ${money.format(dailyLimit)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:10),ClipRRect(borderRadius:BorderRadius.circular(8),child:LinearProgressIndicator(value:dailyLimit<=0?0:(todaySpent/dailyLimit).clamp(0,1),minHeight:9,backgroundColor:const Color(0xFF294565),color:todaySpent>=dailyLimit?const Color(0xFFFF8D9A):const Color(0xFF4B9FFF))),
      const SizedBox(height:8),Text(todaySpent>=dailyLimit?'Daily limit reached':todaySpent>=dailyLimit*.8?'Warning: 80% of your limit used':'${money.format((dailyLimit-todaySpent).clamp(0,double.infinity))} remaining',style:TextStyle(color:todaySpent>=dailyLimit?const Color(0xFFFF8D9A):const Color(0xFF9FB4CE)))
    ]))),
    const SizedBox(height:14),
    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Upcoming expenses',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),TextButton(onPressed:()=>setState(()=>tab=3),child:const Text('View all'))]),
    if(bills.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('No upcoming payments yet. Add one under Plans.')))
    else ...bills.where((b)=>b.due.isAfter(DateTime.now().subtract(const Duration(days:1)))).take(3).map((b)=>_billTile(b)),
    const SizedBox(height:14),const Text('Recent transactions',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    if(txs.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('Add your first income or expense.')))
    else ...txs.take(5).map(_txTile),
  ]);
  Widget _balanceCard()=>Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(
    borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF173B68),Color(0xFF10233E)],begin:Alignment.topLeft,end:Alignment.bottomRight)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('AVAILABLE BALANCE',style:TextStyle(color:Color(0xFFB5CBE4),letterSpacing:1,fontSize:11)),
      const SizedBox(height:8),Text(money.format(balance),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800,color:Colors.white)),
      const SizedBox(height:18),const Divider(color:Color(0xFF426083)),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
        _mini('Income',income,const Color(0xFF56D6A0)),_mini('Expenses',expenses,const Color(0xFFFFA0A8))])
    ]));
  Widget _mini(String label,double value,Color color)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:const TextStyle(color:Color(0xFFB5CBE4))),const SizedBox(height:4),Text(money.format(value),style:TextStyle(color:color,fontWeight:FontWeight.bold))
  ]);
  Widget _stat(String label,double value,Color color,IconData icon)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Icon(icon,color:color),const SizedBox(height:8),Text(label,style:const TextStyle(color:Color(0xFFB5CBE4))),const SizedBox(height:4),Text(money.format(value),style:TextStyle(color:color,fontSize:16,fontWeight:FontWeight.bold))
  ])));
  Widget _txTile(Tx t)=>Card(child:ListTile(leading:CircleAvatar(backgroundColor:const Color(0xFF1B3B5D),child:Icon(t.income?Icons.south_west:Icons.north_east,color:t.income?const Color(0xFF56D6A0):const Color(0xFFFF8D9A))),
    title:Text(t.title),subtitle:Text('${t.category} · ${DateFormat('dd MMM yyyy').format(t.date)}'),
    trailing:Text('${t.income?'+':'−'}${money.format(t.amount)}',style:TextStyle(color:t.income?const Color(0xFF56D6A0):const Color(0xFFFF8D9A),fontWeight:FontWeight.bold))));
  Widget _billTile(Bill b)=>Card(child:ListTile(leading:const Icon(Icons.notifications_active_outlined,color:Color(0xFF65AFFF)),
    title:Text(b.title),subtitle:Text('Due ${DateFormat('dd MMM yyyy').format(b.due)} · Reminder one day before'),
    trailing:Text(money.format(b.amount),style:const TextStyle(fontWeight:FontWeight.bold))));
  Widget _transactions()=>ListView(padding:const EdgeInsets.fromLTRB(16,8,16,100),children:[
    const Text('Transaction history',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    if(txs.isEmpty) const Text('No transactions recorded yet.')
    else ...txs.map((t)=>_txTile(t))
  ]);
  Widget _analytics(){
    final now=DateTime.now(); final weekStart=DateTime(now.year,now.month,now.day).subtract(Duration(days:now.weekday-1));
    final weekly=List.generate(7,(i){final d=weekStart.add(Duration(days:i));return txs.where((t)=>!t.income&&DateUtils.isSameDay(t.date,d)).fold(0.0,(s,t)=>s+t.amount);});
    final maxY=(weekly.fold(0.0,(a,b)=>a>b?a:b)*1.25).clamp(100.0,double.infinity);
    final cats=<String,double>{}; for(final t in txs.where((e)=>!e.income)){cats[t.category]=(cats[t.category]??0)+t.amount;}
    return ListView(padding:const EdgeInsets.all(16),children:[
      const Text('Weekly expense analysis',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
      const SizedBox(height:12),Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('This week · ${money.format(weekly.fold(0.0,(a,b)=>a+b))}',style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
        const SizedBox(height:20),SizedBox(height:190,child:BarChart(BarChartData(maxY:maxY,gridData:const FlGridData(show:false),borderData:FlBorderData(show:false),
          titlesData:FlTitlesData(leftTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),topTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),
            rightTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),bottomTitles:AxisTitles(sideTitles:SideTitles(showTitles:true,getTitlesWidget:(v,m)=>Padding(padding:const EdgeInsets.only(top:8),child:Text(['M','T','W','T','F','S','S'][v.toInt().clamp(0,6)],style:const TextStyle(color:Color(0xFF9FB4CE),fontSize:11))))),
          barGroups:List.generate(7,(i)=>BarChartGroupData(x:i,barRods:[BarChartRodData(toY:weekly[i],color:const Color(0xFF4B9FFF),width:17,borderRadius:BorderRadius.circular(5))]))))),
      ]))),
      const SizedBox(height:14),const Text('Category breakdown',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
      if(cats.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('Your category analysis will appear after you add expenses.')))
      else ...cats.entries.map((e)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text(e.key),Text(money.format(e.value))]),
        const SizedBox(height:8),LinearProgressIndicator(value:expenses==0?0:e.value/expenses,color:const Color(0xFF4B9FFF),backgroundColor:const Color(0xFF294565),minHeight:6)
      ]))))
    ]);
  }
  Widget _plans()=>ListView(padding:const EdgeInsets.fromLTRB(16,8,16,100),children:[
    const Text('Financial plans',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Daily spending limit'),Text(money.format(dailyLimit),style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
      Slider(value:dailyLimit.clamp(100,20000),min:100,max:20000,divisions:199,onChanged:(v)=>setState(()=>dailyLimit=v),onChangeEnd:(_)=>_save()),
      const Text('Adjust your daily budget',style:TextStyle(color:Color(0xFF9FB4CE)))
    ]))),
    const SizedBox(height:12),
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Savings goal'),Text(money.format(savings),style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
      Text('Target: ${money.format(savingsGoal)}'),const SizedBox(height:8),
      LinearProgressIndicator(value:savingsGoal<=0?0:(savings/savingsGoal).clamp(0,1),color:const Color(0xFF56D6A0),backgroundColor:const Color(0xFF294565),minHeight:8),
      const SizedBox(height:10),FilledButton.icon(onPressed:_addSavings,icon:const Icon(Icons.savings_outlined),label:const Text('Add savings'))
    ]))),
    const SizedBox(height:12),
    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Upcoming expenses',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),IconButton(onPressed:_addBill,icon:const Icon(Icons.add_circle,color:Color(0xFF4B9FFF)))]),
    if(bills.isEmpty) const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('No upcoming expenses. Tap + to add a payment.')))
    else ...bills.map((b)=>Card(child:ListTile(leading:const Icon(Icons.event,color:Color(0xFF4B9FFF)),title:Text(b.title),subtitle:Text('Due ${DateFormat('dd MMM yyyy').format(b.due)} · Reminder one day before'),trailing:Text(money.format(b.amount)))))
  ]);
}

class TxDialog extends StatefulWidget { const TxDialog({super.key}); @override State<TxDialog> createState()=>_TxDialogState(); }
class _TxDialogState extends State<TxDialog>{
  final title=TextEditingController(),amount=TextEditingController();
  bool income=false; String category='Food'; DateTime date=DateTime.now();
  final expenses=['Food','Transport','Bills','Shopping','Health','Education','Entertainment','Loan','Other'];
  final incomes=['Salary','Business','Other income'];
  @override Widget build(BuildContext context)=>AlertDialog(title:const Text('Add transaction'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('Expense')),ButtonSegment(value:true,label:Text('Income'))],selected:{income},onSelectionChanged:(s)=>setState(()=>{income=s.first,category=income?'Salary':'Food'})),
    const SizedBox(height:12),TextField(controller:title,decoration:const InputDecoration(labelText:'Description')),
    const SizedBox(height:10),TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Amount (Rs.)')),
    const SizedBox(height:10),DropdownButtonFormField<String>(value:category,decoration:const InputDecoration(labelText:'Category'),items:(income?incomes:expenses).map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v)=>setState(()=>category=v??category)),
    TextButton.icon(onPressed:()async{final d=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(2020),lastDate:DateTime(2100));if(d!=null)setState(()=>date=d);},icon:const Icon(Icons.calendar_month),label:Text(DateFormat('dd MMM yyyy').format(date)))
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){final n=double.tryParse(amount.text);if(n==null||n<=0)return;Navigator.pop(context,Tx(id:DateTime.now().microsecondsSinceEpoch.toString(),title:title.text.trim().isEmpty?category:title.text.trim(),category:category,amount:n,income:income,date:date));},child:const Text('Save'))]);
}
class BillDialog extends StatefulWidget { const BillDialog({super.key}); @override State<BillDialog> createState()=>_BillDialogState(); }
class _BillDialogState extends State<BillDialog>{
  final title=TextEditingController(),amount=TextEditingController(); DateTime due=DateTime.now().add(const Duration(days:7));
  @override Widget build(BuildContext context)=>AlertDialog(title:const Text('Upcoming expense'),content:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:title,decoration:const InputDecoration(labelText:'Expense name')),
    const SizedBox(height:10),TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Amount (Rs.)')),
    TextButton.icon(onPressed:()async{final d=await showDatePicker(context:context,initialDate:due,firstDate:DateTime.now(),lastDate:DateTime(2100));if(d!=null)setState(()=>due=d);},icon:const Icon(Icons.calendar_month),label:Text('Due ${DateFormat('dd MMM yyyy').format(due)}')),
    const Text('A reminder will be scheduled for 9:00 AM, one day before.',style:TextStyle(fontSize:12,color:Color(0xFF9FB4CE)))
  ]),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){final n=double.tryParse(amount.text);if(title.text.trim().isEmpty||n==null||n<=0)return;Navigator.pop(context,Bill(id:DateTime.now().microsecondsSinceEpoch.toString(),title:title.text.trim(),amount:n,due:due));},child:const Text('Save'))]);
}

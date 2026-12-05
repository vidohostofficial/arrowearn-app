import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const base = 'https://spamscorechecker.org/arrowearn/api';

class Api {
  static String? token;
  static late SharedPreferences sp;
  static Future<dynamic> call(String m, String p, [Map? b]) async {
    final h = {'Accept': 'application/json', 'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};
    final u = Uri.parse('$base$p');
    final r = m == 'GET' ? await http.get(u, headers: h) : await http.post(u, headers: h, body: jsonEncode(b ?? {}));
    final j = r.body.isEmpty ? {} : jsonDecode(r.body);
    if (r.statusCode == 401) { sp.remove('t'); token = null; throw 'Session expired. Restart the app.'; }
    if (r.statusCode >= 400) throw (j['message'] ?? 'Error ${r.statusCode}').toString();
    return j;
  }
  static void setToken(String t) { token = t; sp.setString('t', t); }
  static Future<void> init() async {
    sp = await SharedPreferences.getInstance();
    token = sp.getString('t');
    if (token == null) {
      var id = sp.getString('d');
      if (id == null) {
        final r = Random.secure();
        id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        sp.setString('d', id);
      }
      setToken((await call('POST', '/auth/guest', {'device_id': id}))['token']);
    }
  }
}


const ink = Color(0xFF1B1F3B), bg = Color(0xFFF7F7FB), accent = Color(0xFF5B5BF0), gold = Color(0xFFF5B301), green = Color(0xFF2BB673), red = Color(0xFFFF5C5C);

BoxDecoration card([double r = 24]) => BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(r),
    boxShadow: [BoxShadow(color: ink.withAlpha(18), blurRadius: 24, offset: const Offset(0, 8))]);

void toast(BuildContext c, Object m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(m.toString())));

Widget coinPill(Object n) => Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: card(30),
    child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.monetization_on_rounded, color: gold), const SizedBox(width: 6),
      Text('$n', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))]));

ThemeData theme() {
  final b = ThemeData(useMaterial3: true, colorSchemeSeed: accent, scaffoldBackgroundColor: bg);
  final btn = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  final bt = GoogleFonts.nunito(fontSize: 17, fontWeight: FontWeight.w800);
  return b.copyWith(
    textTheme: GoogleFonts.nunitoTextTheme(b.textTheme).apply(bodyColor: ink, displayColor: ink),
    appBarTheme: AppBarTheme(backgroundColor: bg, elevation: 0, centerTitle: true, foregroundColor: ink,
        titleTextStyle: GoogleFonts.nunito(fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 56), shape: btn, textStyle: bt)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 54), shape: btn, textStyle: bt, foregroundColor: ink, side: const BorderSide(color: Colors.black12))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)), backgroundColor: Colors.white));
}

void main() => runApp(MaterialApp(title: 'ArrowEarn', debugShowCheckedModeBanner: false, theme: theme(), home: const Boot()));

class Boot extends StatefulWidget { const Boot({super.key}); @override State<Boot> createState() => _Boot(); }
class _Boot extends State<Boot> {
  late Future<void> f = Api.init();
  @override
  Widget build(BuildContext c) => FutureBuilder(future: f, builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (s.hasError) return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, size: 56, color: Colors.black26), const SizedBox(height: 12),
              const Text('No internet or server problem', style: TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 16),
              FilledButton(onPressed: () => setState(() => f = Api.init()), child: const Text('Retry'))]))));
        return const Home();
      });
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState() => _Home(); }
class _Home extends State<Home> {
  Map? me;
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/me'); setState(() => me = j['user']); } catch (e) { if (mounted) toast(context, e); } }
  play() async {
    try {
      final s = await Api.call('POST', '/level/start');
      await Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(s['level'], s['session'])));
      load();
    } catch (e) { toast(context, e); }
  }
  wallet() async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const Wallet())); load(); }
  @override
  Widget build(BuildContext c) => Scaffold(body: SafeArea(child: me == null ? const Center(child: CircularProgressIndicator()) : Padding(padding: const EdgeInsets.all(20), child: Column(children: [
        Row(children: [const Text('ArrowEarn', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)), const Spacer(), coinPill(me!['coins'])]),
        const Spacer(),
        Container(width: double.infinity, padding: const EdgeInsets.all(28), decoration: card(32), child: Column(children: [
          const Text('LEVEL', style: TextStyle(letterSpacing: 4, fontWeight: FontWeight.w800, color: Colors.black45)),
          Text('${me!['level']}', style: const TextStyle(fontSize: 84, height: 1.1, fontWeight: FontWeight.w900, color: accent)),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: play, icon: const Icon(Icons.play_arrow_rounded, size: 28), label: const Text('PLAY')))])),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: wallet, icon: const Icon(Icons.account_balance_wallet_rounded), label: const Text('Wallet & Withdraw'))),
        if (me!['is_registered'] != true) ...[
          const SizedBox(height: 14),
          Container(padding: const EdgeInsets.fromLTRB(16, 12, 8, 12), decoration: card(20), child: Row(children: [
            const Icon(Icons.shield_rounded, color: gold, size: 30), const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Save your progress', style: TextStyle(fontWeight: FontWeight.w800)),
              Text('Register with email to keep coins and withdraw', style: TextStyle(fontSize: 12, color: Colors.black54))])),
            TextButton(onPressed: () async { await showDialog(context: c, builder: (_) => const Register()); load(); }, child: const Text('Register'))]))],
        const Spacer(),
        const Text('v2 · email login', style: TextStyle(fontSize: 12, color: Colors.black38))]))));
}

class Register extends StatefulWidget { const Register({super.key}); @override State<Register> createState() => _Reg(); }
class _Reg extends State<Register> {
  final ph = TextEditingController(), code = TextEditingController();
  bool sent = false, busy = false;
  go() async {
    setState(() => busy = true);
    try {
      if (!sent) { await Api.call('POST', '/auth/otp/send', {'email': ph.text.trim()}); setState(() => sent = true); }
      else {
        final j = await Api.call('POST', '/auth/otp/verify', {'email': ph.text.trim(), 'code': code.text.trim()});
        if (j['token'] != null) Api.setToken(j['token']);
        if (mounted) { Navigator.pop(context); toast(context, 'Registered!'); }
      }
    } catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }
  @override
  Widget build(BuildContext c) => AlertDialog(title: const Text('Register with email', style: TextStyle(fontWeight: FontWeight.w900)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: ph, keyboardType: TextInputType.emailAddress, enabled: !sent, decoration: const InputDecoration(labelText: 'Email')),
        if (sent) ...[const SizedBox(height: 12), TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'OTP from your email'))]]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(onPressed: busy ? null : go, child: Text(sent ? 'Verify' : 'Send OTP'))]);
}

const dr = [-1, 0, 1, 0], dc = [0, 1, 0, -1];

List<int> gen(int level, int n) {
  final rnd = Random(level * 7919);
  var cells = List.generate(n * n, (i) => i)..shuffle(rnd);
  cells = cells.sublist(0, (n * n * min(0.5 + level * 0.01, 0.85)).round());
  final pos = List.filled(n * n, -1);
  for (var i = 0; i < cells.length; i++) pos[cells[i]] = i;
  final g = List.filled(n * n, -1);
  for (var i = 0; i < cells.length; i++) {
    final c = cells[i];
    final dirs = [0, 1, 2, 3]..shuffle(rnd);
    for (final d in dirs) {
      var r = c ~/ n + dr[d], cl = c % n + dc[d], ok = true;
      while (r >= 0 && r < n && cl >= 0 && cl < n) {
        if (pos[r * n + cl] > i) { ok = false; break; }
        r += dr[d]; cl += dc[d];
      }
      if (ok) { g[c] = d; break; }
    }
    if (g[c] == -1) pos[c] = -1;
  }
  return g;
}

class GameScreen extends StatefulWidget {
  final int level; final String session;
  const GameScreen(this.level, this.session, {super.key});
  @override State<GameScreen> createState() => _Game();
}
class _Game extends State<GameScreen> {
  late int n = min(4 + (widget.level - 1) ~/ 6, 9);
  late List<int> dirs = gen(widget.level, n);
  late List<bool> alive = dirs.map((d) => d != -1).toList();
  int lives = 3, moves = 0; int? bad, hint; bool busy = false;
  final t0 = DateTime.now();

  bool free(int i) {
    final d = dirs[i]; var r = i ~/ n + dr[d], c = i % n + dc[d];
    while (r >= 0 && r < n && c >= 0 && c < n) { if (alive[r * n + c]) return false; r += dr[d]; c += dc[d]; }
    return true;
  }
  tap(int i) {
    if (busy || !alive[i] || lives <= 0) return;
    if (free(i)) {
      HapticFeedback.lightImpact();
      setState(() { alive[i] = false; moves++; hint = null; });
      if (!alive.contains(true)) finish();
    } else {
      HapticFeedback.heavyImpact();
      setState(() { lives--; bad = i; });
      Future.delayed(const Duration(milliseconds: 350), () { if (mounted) setState(() => bad = null); });
      if (lives <= 0) showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
          title: const Text('Out of lives 💔', style: TextStyle(fontWeight: FontWeight.w900)), content: const Text('Try this level again.'), actions: [
            TextButton(onPressed: () { Navigator.pop(context); Navigator.pop(context); }, child: const Text('Home')),
            FilledButton(onPressed: () { Navigator.pop(context); setState(() { alive = dirs.map((d) => d != -1).toList(); lives = 3; moves = 0; }); }, child: const Text('Retry'))]));
    }
  }
  finish() async {
    setState(() => busy = true);
    final left = 6 - DateTime.now().difference(t0).inSeconds;
    if (left > 0) await Future.delayed(Duration(seconds: left)); // server minimum time
    try {
      final j = await Api.call('POST', '/level/complete', {'session': widget.session, 'moves': moves});
      if (!mounted) return;
      await showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8), const Text('🎉', style: TextStyle(fontSize: 56)),
            const Text('Level complete!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)), const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.monetization_on_rounded, color: gold, size: 34), const SizedBox(width: 6),
              Text('+${j['reward']}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: accent))]),
            Text('Total ${j['coins']} coins', style: const TextStyle(color: Colors.black54)),
            if (j['needs_register'] == true) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Register to keep earning coins.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700)))]),
          actions: [SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Continue')))]));
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) { toast(context, e); setState(() => busy = false); } }
  }
  Widget cell(int i) {
    final d = dirs[i];
    if (d == -1) return const SizedBox();
    final a = alive[i];
    return GestureDetector(onTap: () => tap(i), child: AnimatedSlide(duration: const Duration(milliseconds: 300), curve: Curves.easeIn,
        offset: a ? Offset.zero : Offset(dc[d] * 1.8, dr[d] * 1.8),
        child: AnimatedOpacity(duration: const Duration(milliseconds: 300), opacity: a ? 1 : 0,
            child: Container(margin: const EdgeInsets.all(3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                color: bad == i ? red.withAlpha(70) : hint == i ? gold.withAlpha(110) : Colors.transparent),
                child: LayoutBuilder(builder: (c, k) => Transform.rotate(angle: d * pi / 2, child: Icon(Icons.arrow_upward_rounded, size: k.maxWidth * 0.85, color: ink)))))));
  }
  @override
  Widget build(BuildContext c) {
    final left = alive.where((a) => a).length;
    return Scaffold(appBar: AppBar(title: Text('Level ${widget.level}')), body: SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(3, (i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Icon(Icons.favorite_rounded, size: 32, color: i < lives ? red : Colors.black12)))),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(10), decoration: card(28), child: AspectRatio(aspectRatio: 1,
          child: GridView.count(crossAxisCount: n, physics: const NeverScrollableScrollPhysics(), children: List.generate(n * n, cell)))),
      const SizedBox(height: 18),
      Text(busy ? 'Verifying...' : '$left arrows left', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black54)),
      const Spacer(),
      SizedBox(width: double.infinity, child: FilledButton.tonalIcon(onPressed: busy ? null : () => setState(() => hint = List.generate(n * n, (i) => i).firstWhere((i) => alive[i] && free(i), orElse: () => -1)),
          icon: const Icon(Icons.lightbulb_rounded), label: const Text('Hint')))]))));
  }
}

class Wallet extends StatefulWidget { const Wallet({super.key}); @override State<Wallet> createState() => _Wallet(); }
class _Wallet extends State<Wallet> {
  Map? w; final coins = TextEditingController(), upi = TextEditingController();
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/wallet'); setState(() => w = j); } catch (e) { if (mounted) toast(context, e); } }
  withdraw() async {
    try {
      final j = await Api.call('POST', '/withdraw', {'coins': int.tryParse(coins.text) ?? 0, 'upi_id': upi.text.trim()});
      if (mounted) toast(context, j['message']);
      coins.clear(); load();
    } catch (e) { toast(context, e); }
  }
  Color sc(String s) => s == 'paid' ? green : s == 'rejected' ? red : s == 'approved' ? accent : gold;
  @override
  Widget build(BuildContext c) {
    const wt = TextStyle(color: Colors.white);
    return Scaffold(appBar: AppBar(title: const Text('Wallet')), body: w == null ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), gradient: const LinearGradient(colors: [accent, Color(0xFF8A7BFF)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Balance', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
            Text('${w!['coins']}', style: wt.copyWith(fontSize: 46, fontWeight: FontWeight.w900)),
            Text('≈ ₹${(w!['coins'] / w!['coins_per_rupee']).toStringAsFixed(2)}', style: wt.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (w!['coins'] / w!['min_withdraw_coins']).clamp(0.0, 1.0).toDouble(), minHeight: 10, backgroundColor: Colors.white24, color: gold)),
            const SizedBox(height: 6),
            Text('${w!['min_withdraw_coins']} coins needed to withdraw', style: const TextStyle(color: Colors.white70, fontSize: 12))])),
      const SizedBox(height: 20),
      TextField(controller: coins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coins to withdraw')),
      const SizedBox(height: 12),
      TextField(controller: upi, decoration: const InputDecoration(labelText: 'UPI ID (name@bank)')),
      const SizedBox(height: 16),
      FilledButton(onPressed: withdraw, child: const Text('Request withdrawal')),
      const SizedBox(height: 24),
      const Text('Requests', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const SizedBox(height: 10),
      for (final r in (w!['withdrawals'] as List)) Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: card(16), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('₹${r['amount_inr']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)), Text('${r['upi_id']}', style: const TextStyle(color: Colors.black54, fontSize: 13))])),
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: sc('${r['status']}').withAlpha(40), borderRadius: BorderRadius.circular(20)),
            child: Text('${r['status']}'.toUpperCase(), style: TextStyle(color: sc('${r['status']}'), fontWeight: FontWeight.w900, fontSize: 11)))]))]));
  }
}

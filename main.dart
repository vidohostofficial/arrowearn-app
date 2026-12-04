import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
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

void toast(BuildContext c, Object m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m.toString())));

void main() => runApp(MaterialApp(
    title: 'ArrowEarn',
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    home: const Boot()));

class Boot extends StatefulWidget { const Boot({super.key}); @override State<Boot> createState() => _Boot(); }
class _Boot extends State<Boot> {
  late Future<void> f = Api.init();
  @override
  Widget build(BuildContext c) => FutureBuilder(future: f, builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (s.hasError) return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('No internet or server problem'), const SizedBox(height: 12),
              FilledButton(onPressed: () => setState(() => f = Api.init()), child: const Text('Retry'))])));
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
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: const Text('ArrowEarn')),
      body: me == null ? const Center(child: CircularProgressIndicator()) : Padding(padding: const EdgeInsets.all(20), child: Column(children: [
            Card(child: ListTile(leading: const Icon(Icons.monetization_on, color: Colors.amber), title: Text('${me!['coins']} coins'), subtitle: Text('Level ${me!['level']}'))),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, height: 56, child: FilledButton(onPressed: play, child: Text('PLAY LEVEL ${me!['level']}'))),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () async { await Navigator.push(c, MaterialPageRoute(builder: (_) => const Wallet())); load(); }, child: const Text('Wallet / Withdraw'))),
            if (me!['is_registered'] != true) ...[
              const SizedBox(height: 20),
              Card(color: Colors.amber.shade100, child: ListTile(title: const Text('Save your progress'), subtitle: const Text('Register with phone to keep coins and withdraw'),
                  trailing: FilledButton(onPressed: () async { await showDialog(context: c, builder: (_) => const Register()); load(); }, child: const Text('Register'))))
            ]
          ])));
}

class Register extends StatefulWidget { const Register({super.key}); @override State<Register> createState() => _Reg(); }
class _Reg extends State<Register> {
  final ph = TextEditingController(), code = TextEditingController();
  bool sent = false, busy = false;
  go() async {
    setState(() => busy = true);
    try {
      if (!sent) { await Api.call('POST', '/auth/otp/send', {'phone': ph.text.trim()}); setState(() => sent = true); }
      else {
        final j = await Api.call('POST', '/auth/otp/verify', {'phone': ph.text.trim(), 'code': code.text.trim()});
        if (j['token'] != null) Api.setToken(j['token']);
        if (mounted) { Navigator.pop(context); toast(context, 'Registered!'); }
      }
    } catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }
  @override
  Widget build(BuildContext c) => AlertDialog(title: const Text('Register'), content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: ph, keyboardType: TextInputType.phone, maxLength: 10, enabled: !sent, decoration: const InputDecoration(labelText: 'Phone number')),
        if (sent) TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'OTP'))]),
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
  late List<int> g = gen(widget.level, n);
  int lives = 3, moves = 0; int? bad, hint; bool busy = false;
  final t0 = DateTime.now();

  bool free(int i) {
    final d = g[i]; var r = i ~/ n + dr[d], c = i % n + dc[d];
    while (r >= 0 && r < n && c >= 0 && c < n) { if (g[r * n + c] != -1) return false; r += dr[d]; c += dc[d]; }
    return true;
  }
  tap(int i) {
    if (busy || g[i] == -1 || lives <= 0) return;
    if (free(i)) {
      setState(() { g[i] = -1; moves++; hint = null; });
      if (g.every((x) => x == -1)) finish();
    } else {
      setState(() { lives--; bad = i; });
      Future.delayed(const Duration(milliseconds: 300), () { if (mounted) setState(() => bad = null); });
      if (lives <= 0) showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(title: const Text('Out of lives'), actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
            FilledButton(onPressed: () { Navigator.pop(context); setState(() { g = gen(widget.level, n); lives = 3; moves = 0; }); }, child: const Text('Retry'))]));
    }
  }
  finish() async {
    setState(() => busy = true);
    final left = 6 - DateTime.now().difference(t0).inSeconds;
    if (left > 0) await Future.delayed(Duration(seconds: left)); // server minimum time
    try {
      final j = await Api.call('POST', '/level/complete', {'session': widget.session, 'moves': moves});
      if (!mounted) return;
      await showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(title: const Text('Level complete!'),
          content: Text('+${j['reward']} coins\nTotal: ${j['coins']}${j['needs_register'] == true ? '\n\nRegister to keep earning coins.' : ''}'),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))]));
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) { toast(context, e); setState(() => busy = false); } }
  }
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: Text('Level ${widget.level}'), actions: [
        Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Text('❤️' * lives, style: const TextStyle(fontSize: 20))))]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: AspectRatio(aspectRatio: 1, child: GridView.count(
            crossAxisCount: n, physics: const NeverScrollableScrollPhysics(),
            children: List.generate(n * n, (i) => GestureDetector(onTap: () => tap(i), child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8),
                    color: g[i] == -1 ? Colors.transparent : bad == i ? Colors.red.shade300 : hint == i ? Colors.amber : Colors.indigo.shade50),
                child: g[i] == -1 ? null : Transform.rotate(angle: g[i] * pi / 2, child: const Icon(Icons.arrow_upward, color: Colors.indigo, size: 28)))))))),
        if (busy) const Padding(padding: EdgeInsets.all(8), child: Text('Verifying...'))
        else OutlinedButton.icon(onPressed: () => setState(() => hint = List.generate(n * n, (i) => i).firstWhere((i) => g[i] != -1 && free(i), orElse: () => -1)),
            icon: const Icon(Icons.lightbulb), label: const Text('Hint'))]));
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
      if (mounted) toast(context, j['message']); coins.clear(); load();
    } catch (e) { toast(context, e); }
  }
  @override
  Widget build(BuildContext c) => Scaffold(appBar: AppBar(title: const Text('Wallet')),
      body: w == null ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
            Card(child: ListTile(title: Text('${w!['coins']} coins'), subtitle: Text('${w!['coins_per_rupee']} coins = ₹1 · Minimum ${w!['min_withdraw_coins']} coins'))),
            TextField(controller: coins, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Coins to withdraw')),
            TextField(controller: upi, decoration: const InputDecoration(labelText: 'UPI ID (name@bank)')),
            const SizedBox(height: 12), FilledButton(onPressed: withdraw, child: const Text('Request withdrawal')),
            const SizedBox(height: 20), const Text('Requests', style: TextStyle(fontWeight: FontWeight.bold)),
            for (final r in (w!['withdrawals'] as List)) ListTile(title: Text('₹${r['amount_inr']}'), subtitle: Text('${r['upi_id']}'), trailing: Text('${r['status']}'.toUpperCase()))]));
}

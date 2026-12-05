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


const navy = Color(0xFF0B1445), blue = Color(0xFF2F80ED), soft = Color(0xFFEEF2F8), gold = Color(0xFFF5B301), red = Color(0xFFFF4D4D), green = Color(0xFF2BB673), muted = Color(0xFF5B6788);
const dx4 = [0, 1, 0, -1], dy4 = [-1, 0, 1, 0];

void toast(BuildContext c, Object m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, content: Text(m.toString())));
TextStyle ts(double s, [FontWeight w = FontWeight.w800, Color c = navy]) => GoogleFonts.nunito(fontSize: s, fontWeight: w, color: c);
Widget pill(Widget child, [Color bg = soft]) => Container(height: 44, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)), child: Center(child: child));
Widget bigBtn(String t, VoidCallback? f, {Color bg = blue, Color fg = Colors.white, double h = 60, double fs = 20}) => SizedBox(width: double.infinity, height: h,
    child: ElevatedButton(onPressed: f, style: ElevatedButton.styleFrom(backgroundColor: bg, foregroundColor: fg, elevation: 0, shape: const StadiumBorder()), child: Text(t, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ts(fs, FontWeight.w900, fg))));

class Arrow { final List<int> cells; final int dx, dy; List<int> ray = []; Arrow(this.cells, this.dx, this.dy); }

// Har arrow ek mudta hua path hai. Arrow tabhi nikalta hai jab uske head ke aage ka rasta khali ho.
// Arrows isi order mein banaye jaate hain jis order mein nikalne hain, isliye level hamesha solvable hota hai.
class Puzzle {
  final int n; final List<Arrow> arrows = []; late final List<int> owner;
  Puzzle(int level) : n = min(6 + level ~/ 2, 12) {
    final rnd = Random(level * 7919 + 13);
    final maxLen = min(3 + level ~/ 2, 9);
    owner = List.filled(n * n, -1);
    final blocked = List.filled(n * n, false);
    for (var tries = 0; tries < n * n * 12; tries++) {
      final start = rnd.nextInt(n * n);
      if (blocked[start]) continue;
      final path = [start];
      final target = 2 + rnd.nextInt(maxLen - 1);
      while (path.length < target) {
        final cur = path.last, opts = <int>[];
        for (var d = 0; d < 4; d++) {
          final nr = cur ~/ n + dy4[d], nc = cur % n + dx4[d];
          if (nr < 0 || nr >= n || nc < 0 || nc >= n) continue;
          final nx = nr * n + nc;
          if (!blocked[nx] && !path.contains(nx)) opts.add(nx);
        }
        if (opts.isEmpty) break;
        path.add(opts[rnd.nextInt(opts.length)]);
      }
      if (path.length < 2) continue;
      final h = path.last, p = path[path.length - 2];
      final dx = h % n - p % n, dy = h ~/ n - p ~/ n;
      final rayCells = <int>[];
      var rr = h ~/ n + dy, cc = h % n + dx, bad = false;
      while (rr >= 0 && rr < n && cc >= 0 && cc < n) {
        final x = rr * n + cc;
        if (path.contains(x)) { bad = true; break; }
        rayCells.add(x); rr += dy; cc += dx;
      }
      if (bad) continue;
      final id = arrows.length;
      arrows.add(Arrow(path, dx, dy)..ray = rayCells);
      for (final x in path) { owner[x] = id; blocked[x] = true; }
      for (final x in rayCells) { blocked[x] = true; }
    }
  }
  bool free(int id, List<bool> alive) {
    for (final x in arrows[id].ray) { final o = owner[x]; if (o != -1 && alive[o]) return false; }
    return true;
  }
  int hit(Offset p, double cell, List<bool> alive) {
    var best = -1; var bd = 0.9;
    for (var id = 0; id < arrows.length; id++) {
      if (!alive[id]) continue;
      for (final x in arrows[id].cells) {
        final d = (Offset((x % n + .5) * cell, (x ~/ n + .5) * cell) - p).distance / cell;
        if (d < bd) { bd = d; best = id; }
      }
    }
    return best;
  }
}

class BoardPainter extends CustomPainter {
  final Puzzle pz; final List<bool> alive; final int? hint, bad, rem; final double t;
  BoardPainter(this.pz, this.alive, {this.hint, this.bad, this.rem, this.t = 0});
  @override
  void paint(Canvas cv, Size s) {
    final cell = s.width / pz.n;
    for (var id = 0; id < pz.arrows.length; id++) {
      final isRem = id == rem;
      if (!alive[id] && !isRem) continue;
      final a = pz.arrows[id];
      final col = (id == bad ? red : id == hint ? blue : navy).withAlpha(isRem ? (255 * (1 - t)).round() : 255);
      final off = isRem ? Offset(a.dx * t * s.width * 0.7, a.dy * t * s.width * 0.7) : Offset.zero;
      Offset ctr(int x) => Offset((x % pz.n + .5) * cell, (x ~/ pz.n + .5) * cell) + off;
      final line = Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = cell * 0.16..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(ctr(a.cells[0]).dx, ctr(a.cells[0]).dy);
      for (var i = 1; i < a.cells.length; i++) { path.lineTo(ctr(a.cells[i]).dx, ctr(a.cells[i]).dy); }
      cv.drawPath(path, line);
      final h = ctr(a.cells.last), d = Offset(a.dx.toDouble(), a.dy.toDouble()), q = Offset(-d.dy, d.dx);
      final tri = Path()
        ..moveTo((h + d * cell * 0.46).dx, (h + d * cell * 0.46).dy)
        ..lineTo((h + d * cell * 0.04 + q * cell * 0.24).dx, (h + d * cell * 0.04 + q * cell * 0.24).dy)
        ..lineTo((h + d * cell * 0.04 - q * cell * 0.24).dx, (h + d * cell * 0.04 - q * cell * 0.24).dy)..close();
      cv.drawPath(tri, Paint()..color = col..style = PaintingStyle.fill);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter o) => true;
}

void main() => runApp(MaterialApp(title: 'ArrowEarn', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: blue, scaffoldBackgroundColor: Colors.white, textTheme: GoogleFonts.nunitoTextTheme()),
    home: const Boot()));

class Boot extends StatefulWidget { const Boot({super.key}); @override State<Boot> createState() => _Boot(); }
class _Boot extends State<Boot> {
  late Future<void> f = Api.init();
  @override
  Widget build(BuildContext c) => FutureBuilder(future: f, builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (s.hasError) return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, size: 56, color: Colors.black26), const SizedBox(height: 12),
              Text('No internet or server problem', style: ts(16)), const SizedBox(height: 16),
              bigBtn('Retry', () => setState(() => f = Api.init()))]))));
        return const Home();
      });
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState() => _Home(); }
class _Home extends State<Home> {
  Map? me; Puzzle? pv; bool canClaim = false;
  @override
  void initState() { super.initState(); load(); }
  load() async {
    try { final j = await Api.call('GET', '/me'); setState(() { me = j['user']; pv = Puzzle(me!['level']); }); }
    catch (e) { if (mounted) toast(context, e); }
    try { final d = await Api.call('GET', '/daily'); if (mounted) setState(() => canClaim = d['can_claim'] == true); } catch (_) {}
  }
  daily() async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyScreen())); load(); }
  play() async {
    try {
      final s = await Api.call('POST', '/level/start');
      await Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(s['level'], s['session'])));
      load();
    } catch (e) { toast(context, e); }
  }
  wallet() async { await Navigator.push(context, MaterialPageRoute(builder: (_) => const Wallet())); load(); }
  @override
  Widget build(BuildContext c) => Scaffold(body: SafeArea(child: me == null ? const Center(child: CircularProgressIndicator()) : Padding(padding: const EdgeInsets.all(24), child: Column(children: [
        Row(children: [pill(Row(children: [const Icon(Icons.monetization_on_rounded, color: gold), const SizedBox(width: 8), Text('${me!['coins']}', style: ts(19))]), const Color(0xFFFFF6DB))]),
        const SizedBox(height: 20),
        Text.rich(TextSpan(text: 'Arrow', style: ts(40, FontWeight.w900), children: [TextSpan(text: 'Earn', style: ts(40, FontWeight.w900, blue))])),
        Text('Clear the arrows. Earn coins.', style: ts(15, FontWeight.w600, muted)),
        Expanded(child: Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: AspectRatio(aspectRatio: 1,
            child: Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: const Color(0xFFF5F8FD), borderRadius: BorderRadius.circular(32)),
                child: CustomPaint(painter: BoardPainter(pv!, List.filled(pv!.arrows.length, true)))))))),
        bigBtn('Play · Level ${me!['level']}', play), const SizedBox(height: 12),
        Row(children: [
          Expanded(child: bigBtn('Wallet', wallet, bg: soft, fg: navy, h: 54, fs: 16)), const SizedBox(width: 12),
          Expanded(child: Stack(clipBehavior: Clip.none, children: [bigBtn('Daily reward', daily, bg: soft, fg: navy, h: 54, fs: 16),
            if (canClaim) Positioned(top: -2, right: 8, child: Container(width: 16, height: 16, decoration: BoxDecoration(color: red, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))))]))]),
        if (me!['is_registered'] != true) Padding(padding: const EdgeInsets.only(top: 14), child: Container(padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(color: const Color(0xFFFFF6DB), borderRadius: BorderRadius.circular(20)), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Save your progress', style: ts(16)), Text('Register with email to withdraw', style: ts(13, FontWeight.w600, muted))])),
          ElevatedButton(onPressed: () async { await showDialog(context: c, builder: (_) => const Register()); load(); },
              style: ElevatedButton.styleFrom(backgroundColor: navy, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: const Text('Register'))]))),
        const SizedBox(height: 6), Text('v3.4', style: ts(11, FontWeight.w600, Colors.black38))]))));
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
  Widget build(BuildContext c) => AlertDialog(title: Text('Register with email', style: ts(22, FontWeight.w900)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: ph, keyboardType: TextInputType.emailAddress, enabled: !sent, decoration: const InputDecoration(labelText: 'Email')),
        if (sent) TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'OTP from your email'))]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(onPressed: busy ? null : go, child: Text(sent ? 'Verify' : 'Send OTP'))]);
}

class GameScreen extends StatefulWidget {
  final int level; final String session;
  const GameScreen(this.level, this.session, {super.key});
  @override State<GameScreen> createState() => _Game();
}
class _Game extends State<GameScreen> with SingleTickerProviderStateMixin {
  late final Puzzle pz = Puzzle(widget.level);
  late List<bool> alive = List.filled(pz.arrows.length, true);
  late final AnimationController ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  int lives = 3, moves = 0; int? bad, hint, rem; bool busy = false;
  final t0 = DateTime.now();
  @override
  void initState() {
    super.initState();
    ctl.addListener(() => setState(() {}));
    ctl.addStatusListener((s) { if (s == AnimationStatus.completed) setState(() => rem = null); });
  }
  @override
  void dispose() { ctl.dispose(); super.dispose(); }
  tap(Offset p, double bs) {
    if (busy || lives <= 0) return;
    final id = pz.hit(p, bs / pz.n, alive);
    if (id < 0) return;
    if (pz.free(id, alive)) {
      HapticFeedback.lightImpact();
      setState(() { alive[id] = false; rem = id; hint = null; moves++; });
      ctl.forward(from: 0);
      if (!alive.contains(true)) finish();
    } else {
      HapticFeedback.heavyImpact();
      setState(() { lives--; bad = id; });
      Future.delayed(const Duration(milliseconds: 350), () { if (mounted) setState(() => bad = null); });
      if (lives <= 0) showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
          title: Text('Out of lives', style: ts(22, FontWeight.w900)), content: const Text('Try this level again.'), actions: [
            TextButton(onPressed: () { Navigator.pop(context); Navigator.pop(context); }, child: const Text('Home')),
            FilledButton(onPressed: () { Navigator.pop(context); setState(() { alive = List.filled(pz.arrows.length, true); rem = null; lives = 3; moves = 0; }); }, child: const Text('Retry'))]));
    }
  }
  showHint() {
    int? h;
    for (var i = 0; i < alive.length; i++) { if (alive[i] && pz.free(i, alive)) { h = i; break; } }
    setState(() => hint = h);
  }
  finish() async {
    setState(() => busy = true);
    final left = 6 - DateTime.now().difference(t0).inSeconds;
    if (left > 0) await Future.delayed(Duration(seconds: left)); // server minimum time
    try {
      final j = await Api.call('POST', '/level/complete', {'session': widget.session, 'moves': moves});
      if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => Complete(j, pz)));
    } catch (e) { if (mounted) { toast(context, e); setState(() => busy = false); } }
  }
  @override
  Widget build(BuildContext c) {
    final left = alive.where((a) => a).length;
    return Scaffold(body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: Row(children: [
        IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.chevron_left_rounded, color: blue, size: 36)),
        Expanded(child: Center(child: Text('Level ${widget.level}', style: ts(24)))), const SizedBox(width: 48)])),
      Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 0), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        pill(Text('$left left', style: ts(17, FontWeight.w800, muted))),
        Row(children: List.generate(3, (i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Icon(Icons.favorite_rounded, size: 34, color: i < lives ? red : Colors.black12)))),
        pill(Text(busy ? 'Checking' : 'Normal', style: ts(17, FontWeight.w800, muted)))])),
      Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(20), child: LayoutBuilder(builder: (c, k) {
        final bs = min(k.maxWidth, k.maxHeight);
        return SizedBox(width: bs, height: bs, child: GestureDetector(onTapUp: (d) => tap(d.localPosition, bs),
            child: CustomPaint(painter: BoardPainter(pz, alive, hint: hint, bad: bad, rem: rem, t: ctl.value))));
      })))),
      Padding(padding: const EdgeInsets.only(bottom: 36), child: Material(color: Colors.white, elevation: 6, shape: const CircleBorder(),
          child: InkWell(customBorder: const CircleBorder(), onTap: busy ? null : showHint, child: const SizedBox(width: 76, height: 76, child: Icon(Icons.lightbulb_rounded, color: gold, size: 40)))))])));
  }
}

class Complete extends StatelessWidget {
  final Map j; final Puzzle pz;
  const Complete(this.j, this.pz, {super.key});
  next(BuildContext c) async {
    try {
      final s = await Api.call('POST', '/level/start');
      if (c.mounted) Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => GameScreen(s['level'], s['session'])));
    } catch (e) { if (c.mounted) toast(c, e); }
  }
  @override
  Widget build(BuildContext c) => Scaffold(body: Container(
      decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -0.1), radius: 1.1, colors: [Color(0xFF37A9FF), Color(0xFF1766E0)])),
      child: SafeArea(child: Padding(padding: const EdgeInsets.all(24), child: Column(children: [
        const SizedBox(height: 48),
        Text('Level Completed!', style: ts(36, FontWeight.w900, Colors.white)),
        Expanded(child: Center(child: AspectRatio(aspectRatio: 1, child: Container(padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: const [BoxShadow(color: Color(0x4D001E64), blurRadius: 40, offset: Offset(0, 20))]),
            child: CustomPaint(painter: BoardPainter(pz, List.filled(pz.arrows.length, true))))))),
        pill(Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.monetization_on_rounded, color: gold, size: 30), const SizedBox(width: 8), Text('+${j['reward']} coins', style: ts(24, FontWeight.w900))]), const Color(0xFFFFF6DB)),
        if (j['needs_register'] == true) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Register to keep earning coins', style: ts(15, FontWeight.w700, Colors.white))),
        const SizedBox(height: 28),
        bigBtn('Next Game', () => next(c), bg: Colors.white, fg: blue, h: 68),
        TextButton(onPressed: () => Navigator.popUntil(c, (r) => r.isFirst), child: Text('Main', style: ts(22, FontWeight.w800, Colors.white)))])))));
}

const wInk = Color(0xFF0F1B3D), wMuted = Color(0xFF4A5675), wBlue = Color(0xFF1A56C8), wGold = Color(0xFFFFC83D), wField = Color(0xFFEEF1F7), wBg = Color(0xFFF4F7FD), wLine = Color(0xFFC3CFE6);
String fmt(num n) => n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

class DashedBorder extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    final p = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(24)));
    final paint = Paint()..color = wLine..style = PaintingStyle.stroke..strokeWidth = 2;
    for (final m in p.computeMetrics()) { var d = 0.0; while (d < m.length) { cv.drawPath(m.extractPath(d, d + 8), paint); d += 14; } }
  }
  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

class Wallet extends StatefulWidget { const Wallet({super.key}); @override State<Wallet> createState() => _Wallet(); }
class _Wallet extends State<Wallet> {
  Map? w; String method = 'upi'; bool busy = false;
  final coins = TextEditingController(), pid = TextEditingController();
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/wallet'); setState(() => w = j); } catch (e) { if (mounted) toast(context, e); } }
  int get amt => int.tryParse(coins.text.replaceAll(',', '').trim()) ?? 0;
  bool get idOk => method == 'upi' ? RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(pid.text.trim()) : RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(pid.text.trim());
  bool get can => w != null && !busy && amt >= w!['min_withdraw_coins'] && amt <= w!['coins'] && idOk;
  withdraw() async {
    setState(() => busy = true);
    try {
      final j = await Api.call('POST', '/withdraw', {'coins': amt, 'upi_id': pid.text.trim(), 'method': method});
      if (mounted) toast(context, j['message']);
      coins.clear(); await load();
    } catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }
  Color sc(String s) => s == 'paid' ? green : s == 'rejected' ? red : s == 'approved' ? blue : gold;
  Widget tab(String m, String label) {
    final on = method == m;
    return Expanded(child: GestureDetector(onTap: () => setState(() { method = m; pid.clear(); }), child: Container(height: 56, alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? wBlue : Colors.white, borderRadius: BorderRadius.circular(18), border: on ? null : Border.all(color: wLine, width: 2)),
        child: Text(label, style: ts(17, FontWeight.w800, on ? Colors.white : wInk)))));
  }
  Widget field(Widget child) => Container(decoration: BoxDecoration(color: wField, borderRadius: BorderRadius.circular(18)), child: child);
  @override
  Widget build(BuildContext c) {
    if (w == null) return const Scaffold(backgroundColor: wBg, body: Center(child: CircularProgressIndicator()));
    final bal = w!['coins'] as int, min = w!['min_withdraw_coins'] as int, cpr = w!['coins_per_rupee'] as num, ipu = (w!['inr_per_usd'] ?? 88) as num;
    final rupees = amt / cpr, usd = rupees / ipu;
    final reqs = w!['withdrawals'] as List;
    final white = ts(14, FontWeight.w700, Colors.white);
    return Scaffold(backgroundColor: wBg, body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.pop(c), child: const SizedBox(width: 48, height: 48, child: Icon(Icons.arrow_back_rounded, color: wInk)))),
        Expanded(child: Center(child: Text('Wallet', style: ts(28, FontWeight.w900, wInk)))), const SizedBox(width: 48)]),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A56C8), Color(0xFF2B7AE8)]),
          boxShadow: [BoxShadow(color: wBlue.withAlpha(70), blurRadius: 28, offset: const Offset(0, 12))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Text('Available balance', style: ts(17, FontWeight.w800, Colors.white)), const Spacer(),
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Colors.white.withAlpha(50), borderRadius: BorderRadius.circular(20)), child: Text('$cpr coins = ₹1', style: ts(13, FontWeight.w700, Colors.white)))]),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [const Icon(Icons.monetization_on_rounded, color: wGold, size: 58), const SizedBox(width: 12),
              Text(fmt(bal), style: ts(54, FontWeight.w900, Colors.white)), const SizedBox(width: 8), Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('coins', style: ts(18, FontWeight.w700, Colors.white)))]),
            Text('≈ ₹${(bal / cpr).toStringAsFixed(2)}', style: ts(22, FontWeight.w800, Colors.white)),
            const SizedBox(height: 14),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (bal / min).clamp(0.0, 1.0).toDouble(), minHeight: 10, backgroundColor: Colors.white.withAlpha(60), color: wGold)),
            const SizedBox(height: 8),
            Row(children: [Text('${fmt(bal)} / ${fmt(min)} coins', style: white), const Spacer(), Text('Min ₹${fmt(min / cpr)}', style: white)]),
            const SizedBox(height: 14),
            Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: Colors.white.withAlpha(40), borderRadius: BorderRadius.circular(16)),
                child: bal >= min ? Text('You can withdraw now', style: ts(15, FontWeight.w700, Colors.white))
                    : Text.rich(TextSpan(style: ts(15, FontWeight.w600, Colors.white), children: [const TextSpan(text: 'Earn '), TextSpan(text: fmt(min - bal), style: ts(15, FontWeight.w900, Colors.white)), const TextSpan(text: ' more coins to unlock withdrawal')])))])),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: wInk.withAlpha(14), blurRadius: 20, offset: const Offset(0, 6))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Withdraw to', style: ts(17, FontWeight.w800, wInk)), const SizedBox(height: 10),
            Row(children: [tab('upi', 'UPI'), const SizedBox(width: 12), tab('paypal', 'PayPal')]),
            const SizedBox(height: 18), Text('Coins to withdraw', style: ts(17, FontWeight.w800, wInk)), const SizedBox(height: 8),
            field(Row(children: [
              Expanded(child: TextField(controller: coins, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), style: ts(18, FontWeight.w700, wInk),
                  decoration: InputDecoration(border: InputBorder.none, hintText: 'Min ${fmt(min)}', hintStyle: ts(18, FontWeight.w600, Colors.black38), contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18)))),
              GestureDetector(onTap: () => setState(() => coins.text = '$bal'), child: Container(margin: const EdgeInsets.only(right: 10), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(color: const Color(0xFFDCE8FC), borderRadius: BorderRadius.circular(14)), child: Text('Max', style: ts(16, FontWeight.w800, wBlue))))])),
            const SizedBox(height: 6),
            Text.rich(TextSpan(style: ts(15, FontWeight.w600, wMuted), children: [const TextSpan(text: 'You will get: '),
              TextSpan(text: method == 'upi' ? '₹${rupees.toStringAsFixed(2)}' : '\$${usd.toStringAsFixed(2)}', style: ts(15, FontWeight.w900, wInk))])),
            const SizedBox(height: 14), Text(method == 'upi' ? 'UPI ID' : 'PayPal email', style: ts(17, FontWeight.w800, wInk)), const SizedBox(height: 8),
            field(TextField(controller: pid, keyboardType: TextInputType.emailAddress, autocorrect: false, onChanged: (_) => setState(() {}), style: ts(17, FontWeight.w700, wInk),
                decoration: InputDecoration(border: InputBorder.none, hintText: method == 'upi' ? 'name@bank' : 'name@email.com', hintStyle: ts(17, FontWeight.w600, Colors.black38), contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18)))),
            const SizedBox(height: 6),
            Text(method == 'upi' ? 'Double-check the ID. Payout goes here.' : 'Use the email linked to your PayPal account. Payout is sent in USD.', style: ts(14, FontWeight.w600, wMuted)),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, height: 60, child: ElevatedButton.icon(onPressed: can ? withdraw : null, icon: Icon(can ? Icons.arrow_forward_rounded : Icons.lock_outline_rounded),
                label: Text(busy ? 'Sending...' : 'Request withdrawal', style: ts(18, FontWeight.w800, can ? Colors.white : wInk)),
                style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: wBlue, foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFFAABDE3), disabledForegroundColor: wInk, shape: const StadiumBorder())))])),
      const SizedBox(height: 22), Text('Requests', style: ts(26, FontWeight.w900, wInk)), const SizedBox(height: 12),
      if (reqs.isEmpty) CustomPaint(painter: DashedBorder(), child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20), child: Column(children: [
        const Icon(Icons.receipt_long_outlined, size: 48, color: wMuted), const SizedBox(height: 10),
        Text('No requests yet', style: ts(20, FontWeight.w900, wInk)), const SizedBox(height: 6),
        Text('Your withdrawals and their status (Pending, Paid) will show up here.', textAlign: TextAlign.center, style: ts(15, FontWeight.w600, wMuted))])))
      else for (final r in reqs) Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['method'] == 'paypal' ? '\$${r['amount_usd']}' : '₹${r['amount_inr']}', style: ts(19, FontWeight.w900, wInk)),
              Text('${r['method'] == 'paypal' ? 'PayPal' : 'UPI'} · ${r['upi_id']}', style: ts(13, FontWeight.w600, wMuted))])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(color: sc('${r['status']}').withAlpha(40), borderRadius: BorderRadius.circular(20)),
                child: Text('${r['status']}'.toUpperCase(), style: ts(12, FontWeight.w900, sc('${r['status']}'))))]))])));
  }
}

class DailyScreen extends StatefulWidget { const DailyScreen({super.key}); @override State<DailyScreen> createState() => _Daily(); }
class _Daily extends State<DailyScreen> {
  Map? d; bool busy = false;
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/daily'); setState(() => d = j); } catch (e) { if (mounted) toast(context, e); } }
  claim() async {
    setState(() => busy = true);
    try {
      final j = await Api.call('POST', '/daily/claim');
      if (mounted) toast(context, '+${j['reward']} coins added!');
      await load();
    } catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }
  Widget coin(double sz) => Container(width: sz, height: sz, decoration: BoxDecoration(color: wGold, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE09A00), width: 3)),
      child: Icon(Icons.monetization_on_outlined, color: const Color(0xFFB87800), size: sz * 0.6));
  Widget tile(int i) {
    final rewards = d!['rewards'] as List, done = d!['done'] as int, can = d!['can_claim'] == true;
    final claimed = i < done, nextIdx = can ? (d!['day'] as int) - 1 : (done >= 7 ? 0 : done), isNext = i == nextIdx;
    final label = claimed ? 'Claimed' : isNext ? (can ? 'Today' : 'Tomorrow') : '';
    final lc = claimed ? const Color(0xFF1B7F52) : wBlue;
    return Expanded(child: Container(height: 116, decoration: BoxDecoration(color: claimed ? const Color(0xFFE3F6EA) : Colors.white, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: claimed ? const Color(0xFF1FA463) : isNext ? wBlue : wLine, width: claimed || isNext ? 3 : 2)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Day ${i + 1}', style: ts(17, FontWeight.w800, wInk)), const SizedBox(height: 4),
          claimed ? Container(width: 40, height: 40, decoration: const BoxDecoration(color: Color(0xFF1FA463), shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 28)) : coin(40),
          const SizedBox(height: 2), Text('+${rewards[i]}', style: ts(26, FontWeight.w900, wInk)),
          if (label.isNotEmpty) Text(label, style: ts(14, FontWeight.w800, lc))])));
  }
  @override
  Widget build(BuildContext c) {
    if (d == null) return const Scaffold(backgroundColor: wBg, body: Center(child: CircularProgressIndicator()));
    final rewards = d!['rewards'] as List, done = d!['done'] as int, can = d!['can_claim'] == true;
    final total = rewards.fold<int>(0, (a, b) => a + (b as int)), tomorrow = rewards[done >= 7 ? 0 : done];
    return Scaffold(backgroundColor: wBg, body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: Row(children: [
        Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.pop(c), child: const SizedBox(width: 48, height: 48, child: Icon(Icons.arrow_back_rounded, color: wInk)))),
        Expanded(child: Center(child: Text('Daily reward', style: ts(28, FontWeight.w900, wInk)))), const SizedBox(width: 48)])),
      Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(children: [
        Container(width: double.infinity, padding: const EdgeInsets.all(20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A56C8), Color(0xFF2B7AE8)]),
            boxShadow: [BoxShadow(color: wBlue.withAlpha(70), blurRadius: 28, offset: const Offset(0, 12))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Your streak', style: ts(16, FontWeight.w700, Colors.white)),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('$done', style: ts(50, FontWeight.w900, Colors.white)), const SizedBox(width: 8),
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('of 7 days', style: ts(18, FontWeight.w700, Colors.white)))])]),
                const Spacer(),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('Day 7 bonus', style: ts(16, FontWeight.w700, Colors.white)),
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('+${rewards[6]} coins', style: ts(26, FontWeight.w900, wGold)))])]),
              const SizedBox(height: 6),
              Row(children: List.generate(7, (i) => Expanded(child: Container(height: 10, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(color: i < done ? wGold : Colors.white.withAlpha(70), borderRadius: BorderRadius.circular(6)))))),
              const SizedBox(height: 14), Text('Come back every day to reach the biggest bonus.', style: ts(16, FontWeight.w700, Colors.white))])),
        const SizedBox(height: 16),
        Row(children: [tile(0), const SizedBox(width: 12), tile(1), const SizedBox(width: 12), tile(2)]), const SizedBox(height: 12),
        Row(children: [tile(3), const SizedBox(width: 12), tile(4), const SizedBox(width: 12), tile(5)]), const SizedBox(height: 16),
        Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: wGold, width: 2.5),
            gradient: const LinearGradient(colors: [Color(0xFFFFF3CC), Color(0xFFFFE4A0)])),
            child: Row(children: [
              Container(width: 56, height: 56, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFC98A00), size: 34)),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Day 7 · Mega bonus', style: ts(16, FontWeight.w800, const Color(0xFF8A5A00))), Text('+${rewards[6]} coins', style: ts(26, FontWeight.w900, wInk))])),
              Icon(done >= 7 ? Icons.check_circle_rounded : Icons.lock_outline_rounded, color: done >= 7 ? const Color(0xFF1FA463) : const Color(0xFF8A5A00), size: 28)])),
        const SizedBox(height: 16),
        Text.rich(TextSpan(style: ts(17, FontWeight.w600, wMuted), children: [const TextSpan(text: 'Total this week: '), TextSpan(text: '$total coins', style: ts(17, FontWeight.w900, wInk))]))]))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(children: [
        SizedBox(width: double.infinity, height: 62, child: ElevatedButton.icon(onPressed: can && !busy ? claim : null, icon: Icon(can ? Icons.card_giftcard_rounded : Icons.access_time_rounded),
            label: Text(can ? (busy ? 'Claiming...' : 'Claim +${rewards[(d!['day'] as int) - 1]} coins') : 'Come back tomorrow', style: ts(19, FontWeight.w800, can ? Colors.white : wInk)),
            style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: wBlue, foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFFC9D5EC), disabledForegroundColor: wInk, shape: const StadiumBorder()))),
        const SizedBox(height: 8),
        Text(can ? 'Claim today to keep your streak going' : "Tomorrow's reward: +$tomorrow coins", style: ts(15, FontWeight.w600, wMuted))]))])));
  }
}

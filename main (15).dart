import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:url_launcher/url_launcher.dart';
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
    child: ElevatedButton(onPressed: f == null ? null : () { Sfx.play('button'); f?.call(); }, style: ElevatedButton.styleFrom(backgroundColor: bg, foregroundColor: fg, elevation: 0, shape: const StadiumBorder()), child: Text(t, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: ts(fs, FontWeight.w900, fg))));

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
    // Phase 2: bachi hui khali jagah bharna. Ye arrows sabse pehle nikalne wale hain, isliye unka rasta bilkul khali rakha jaata hai
    for (var tries = 0; tries < n * n * 20; tries++) {
      final start = rnd.nextInt(n * n);
      if (owner[start] != -1) continue;
      final path = [start];
      final target = 2 + rnd.nextInt(maxLen - 1);
      while (path.length < target) {
        final cur = path.last, opts = <int>[];
        for (var d = 0; d < 4; d++) {
          final nr = cur ~/ n + dy4[d], nc = cur % n + dx4[d];
          if (nr < 0 || nr >= n || nc < 0 || nc >= n) continue;
          final nx = nr * n + nc;
          if (owner[nx] == -1 && !path.contains(nx)) opts.add(nx);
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
        if (owner[x] != -1 || path.contains(x)) { bad = true; break; }
        rayCells.add(x); rr += dy; cc += dx;
      }
      if (bad) continue;
      final id = arrows.length;
      arrows.add(Arrow(path, dx, dy)..ray = rayCells);
      for (final x in path) { owner[x] = id; }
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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addObserver(Life());
  runApp(MaterialApp(title: 'ArrowEarn', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: blue, scaffoldBackgroundColor: Colors.white, textTheme: GoogleFonts.nunitoTextTheme()),
    builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: MediaQuery.of(c).textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.15)),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child!))),
    home: const Boot()));
}

class Boot extends StatefulWidget { const Boot({super.key}); @override State<Boot> createState() => _Boot(); }
class _Boot extends State<Boot> {
  late Future<void> f = Api.init().then((_) => Sfx.load());
  @override
  Widget build(BuildContext c) => FutureBuilder(future: f, builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (s.hasError) return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, size: 56, color: Colors.black26), const SizedBox(height: 12),
              Text('No internet or server problem', style: ts(16)), const SizedBox(height: 16),
              bigBtn('Retry', () => setState(() => f = Api.init().then((_) => Sfx.load())))]))));
        return const Shell();
      });
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState() => _Home(); }
class _Home extends State<Home> {
  Map? me; Puzzle? pv; bool canClaim = false;
  @override
  void initState() { super.initState(); load(); Sfx.startMusic(); }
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
        Row(children: [pill(Row(children: [const Icon(Icons.monetization_on_rounded, color: gold), const SizedBox(width: 8), Text('${me!['coins']}', style: ts(19))]), const Color(0xFFFFF6DB)), const Spacer(),
          IconButton(onPressed: () => setState(() => Sfx.setSfx(!Sfx.on)), icon: Icon(Sfx.on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Sfx.on ? blue : muted, size: 28)),
          IconButton(onPressed: () => setState(() => Sfx.setMusic(!Sfx.musicOn)), icon: Icon(Sfx.musicOn ? Icons.music_note_rounded : Icons.music_off_rounded, color: Sfx.musicOn ? blue : muted, size: 28))]),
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
        const SizedBox(height: 6), Text('v4.0', style: ts(11, FontWeight.w600, Colors.black38))]))));
}

class Register extends StatefulWidget { const Register({super.key}); @override State<Register> createState() => _Reg(); }
class _Reg extends State<Register> {
  final ph = TextEditingController(), code = TextEditingController();
  bool sent = false, busy = false; int wait = 0; String? err; Timer? timer;
  void countdown() {
    timer?.cancel(); wait = 60;
    timer = Timer.periodic(const Duration(seconds: 1), (t) { if (!mounted) { t.cancel(); return; } setState(() { wait--; if (wait <= 0) t.cancel(); }); });
  }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }
  Future<void> send() async {
    setState(() { busy = true; err = null; });
    try { await Api.call('POST', '/auth/otp/send', {'email': ph.text.trim()}); sent = true; countdown(); }
    catch (e) { err = e.toString(); }
    if (mounted) setState(() => busy = false);
  }
  Future<void> verify() async {
    setState(() { busy = true; err = null; });
    try {
      final j = await Api.call('POST', '/auth/otp/verify', {'email': ph.text.trim(), 'code': code.text.trim()});
      if (j['token'] != null) Api.setToken(j['token']);
      if (mounted) { Navigator.pop(context); toast(context, 'Registered!'); }
    } catch (e) { err = e.toString(); }
    if (mounted) setState(() => busy = false);
  }
  @override
  Widget build(BuildContext c) => Dialog(backgroundColor: Colors.white, insetPadding: const EdgeInsets.all(20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 64, height: 64, decoration: const BoxDecoration(color: Color(0xFFDCE8FC), shape: BoxShape.circle), child: const Icon(Icons.mark_email_unread_rounded, color: wBlue, size: 32)),
        const SizedBox(height: 14),
        Text(sent ? 'Enter the code' : 'Register with email', style: ts(24, FontWeight.w900, wInk), textAlign: TextAlign.center), const SizedBox(height: 6),
        Text(sent ? 'We sent a 6-digit code to ${ph.text.trim()}' : 'Save your progress and unlock withdrawals.', style: ts(15, FontWeight.w600, wMuted), textAlign: TextAlign.center), const SizedBox(height: 18),
        if (!sent) TextField(controller: ph, keyboardType: TextInputType.emailAddress, autocorrect: false, style: ts(17, FontWeight.w700, wInk),
            decoration: InputDecoration(hintText: 'name@email.com', filled: true, fillColor: wField, prefixIcon: const Icon(Icons.alternate_email_rounded), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)))
        else TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, style: ts(28, FontWeight.w900, wInk).copyWith(letterSpacing: 10),
            decoration: InputDecoration(counterText: '', hintText: '------', filled: true, fillColor: wField, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: ts(14, FontWeight.w700, red), textAlign: TextAlign.center)),
        const SizedBox(height: 16),
        bigBtn(busy ? 'Please wait...' : (sent ? 'Verify' : 'Send OTP'), busy ? null : (sent ? verify : send)),
        if (sent) TextButton(onPressed: wait > 0 || busy ? null : send, child: Text(wait > 0 ? 'Resend in ${wait}s' : 'Resend code', style: ts(15, FontWeight.w800, wBlue))),
        TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel', style: ts(15, FontWeight.w700, wMuted)))])));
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
      if (Sfx.vibe) HapticFeedback.lightImpact();
      Sfx.tapClear();
      setState(() { alive[id] = false; rem = id; hint = null; moves++; });
      ctl.forward(from: 0);
      if (!alive.contains(true)) finish();
    } else {
      if (Sfx.vibe) HapticFeedback.heavyImpact();
      Sfx.resetCombo(); Sfx.play('wrong');
      setState(() { lives--; bad = id; });
      Future.delayed(const Duration(milliseconds: 350), () { if (mounted) setState(() => bad = null); });
      if (lives <= 0) Sfx.play('lose');
      if (lives <= 0) showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
          title: Text('Out of lives', style: ts(22, FontWeight.w900)), content: const Text('Try this level again.'), actions: [
            TextButton(onPressed: () { Navigator.pop(context); Navigator.pop(context); }, child: const Text('Home')),
            FilledButton(onPressed: () { Navigator.pop(context); setState(() { alive = List.filled(pz.arrows.length, true); rem = null; lives = 3; moves = 0; }); }, child: const Text('Retry'))]));
    }
  }
  showHint() {
    Sfx.play('hint');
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
      if (mounted) { Sfx.play('level_complete'); Future.delayed(const Duration(milliseconds: 900), () => Sfx.play('coin')); Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => Complete(j, pz))); }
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

class DailyScreen extends StatefulWidget { final bool embedded; const DailyScreen({super.key, this.embedded = false}); @override State<DailyScreen> createState() => _Daily(); }
class _Daily extends State<DailyScreen> {
  Map? d; bool busy = false;
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/daily'); setState(() => d = j); } catch (e) { if (mounted) toast(context, e); } }
  claim() async {
    setState(() => busy = true);
    try {
      final j = await Api.call('POST', '/daily/claim');
      Sfx.play('daily_claim'); Future.delayed(const Duration(milliseconds: 600), () => Sfx.play('coin'));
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
    return Expanded(child: Container(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4), decoration: BoxDecoration(color: claimed ? const Color(0xFFE3F6EA) : Colors.white, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: claimed ? const Color(0xFF1FA463) : isNext ? wBlue : wLine, width: claimed || isNext ? 3 : 2)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Day ${i + 1}', style: ts(15, FontWeight.w800, wInk)), const SizedBox(height: 8),
          claimed ? Container(width: 38, height: 38, decoration: const BoxDecoration(color: Color(0xFF1FA463), shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 26)) : coin(38),
          const SizedBox(height: 8), Text('+${rewards[i]}', style: ts(22, FontWeight.w900, wInk)),
          SizedBox(height: 20, child: Center(child: Text(label, style: ts(13, FontWeight.w800, claimed ? const Color(0xFF1B7F52) : wBlue))))])));
  }
  Widget tileRow(int a) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tile(a), const SizedBox(width: 10), tile(a + 1), const SizedBox(width: 10), tile(a + 2)]));
  @override
  Widget build(BuildContext c) {
    if (d == null) return const Scaffold(backgroundColor: wBg, body: Center(child: CircularProgressIndicator()));
    final rewards = d!['rewards'] as List, done = d!['done'] as int, can = d!['can_claim'] == true;
    final total = rewards.fold<int>(0, (a, b) => a + (b as int)), tomorrow = rewards[done >= 7 ? 0 : done];
    return Scaffold(backgroundColor: wBg, body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: Row(children: [
        widget.embedded ? const SizedBox(width: 48) : Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.pop(c), child: const SizedBox(width: 48, height: 48, child: Icon(Icons.arrow_back_rounded, color: wInk)))),
        Expanded(child: Center(child: Text('Daily reward', style: ts(26, FontWeight.w900, wInk)))), const SizedBox(width: 48)])),
      Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 12), child: Column(children: [
        Container(width: double.infinity, padding: const EdgeInsets.all(20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A56C8), Color(0xFF2B7AE8)]),
            boxShadow: [BoxShadow(color: wBlue.withAlpha(70), blurRadius: 28, offset: const Offset(0, 12))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Your streak', style: ts(15, FontWeight.w700, Colors.white)),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('$done', style: ts(46, FontWeight.w900, Colors.white)), const SizedBox(width: 8), Padding(padding: const EdgeInsets.only(bottom: 9), child: Text('of 7 days', style: ts(16, FontWeight.w700, Colors.white)))])])),
                const SizedBox(width: 8),
                Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('Day 7 bonus', style: ts(15, FontWeight.w700, Colors.white)),
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: FittedBox(fit: BoxFit.scaleDown, child: Text('+${rewards[6]} coins', style: ts(24, FontWeight.w900, wGold))))]))]),
              const SizedBox(height: 8),
              Row(children: List.generate(7, (i) => Expanded(child: Container(height: 10, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i < done ? wGold : Colors.white.withAlpha(70), borderRadius: BorderRadius.circular(6)))))),
              const SizedBox(height: 12), Text('Come back every day to reach the biggest bonus.', style: ts(15, FontWeight.w700, Colors.white))])),
        const SizedBox(height: 14), tileRow(0), const SizedBox(height: 10), tileRow(3), const SizedBox(height: 14),
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: wGold, width: 2.5), gradient: const LinearGradient(colors: [Color(0xFFFFF3CC), Color(0xFFFFE4A0)])),
            child: Row(children: [
              Container(width: 52, height: 52, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.card_giftcard_rounded, color: Color(0xFFC98A00), size: 32)), const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Day 7 · Mega bonus', style: ts(15, FontWeight.w800, const Color(0xFF8A5A00))), Text('+${rewards[6]} coins', style: ts(24, FontWeight.w900, wInk))])),
              Icon(done >= 7 ? Icons.check_circle_rounded : Icons.lock_outline_rounded, color: done >= 7 ? const Color(0xFF1FA463) : const Color(0xFF8A5A00), size: 28)])),
        const SizedBox(height: 14),
        Text.rich(TextSpan(style: ts(16, FontWeight.w600, wMuted), children: [const TextSpan(text: 'Total this week: '), TextSpan(text: '$total coins', style: ts(16, FontWeight.w900, wInk))]))]))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Column(children: [
        SizedBox(width: double.infinity, height: 60, child: ElevatedButton.icon(onPressed: can && !busy ? claim : null, icon: Icon(can ? Icons.card_giftcard_rounded : Icons.access_time_rounded),
            label: Text(can ? (busy ? 'Claiming...' : 'Claim +${rewards[(d!['day'] as int) - 1]} coins') : 'Come back tomorrow', style: ts(18, FontWeight.w800, can ? Colors.white : wInk)),
            style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: wBlue, foregroundColor: Colors.white, disabledBackgroundColor: const Color(0xFFC9D5EC), disabledForegroundColor: wInk, shape: const StadiumBorder()))),
        const SizedBox(height: 6), Text(can ? 'Claim today to keep your streak going' : "Tomorrow's reward: +$tomorrow coins", style: ts(14, FontWeight.w600, wMuted))]))])));
  }
}

const webBase = 'https://spamscorechecker.org/arrowearn';
const pageBg = Color(0xFFF4F7FD);

Widget subPage(String title, Widget body) => Scaffold(backgroundColor: pageBg, body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 6), child: Row(children: [
        Builder(builder: (c) => Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.maybePop(c),
            child: const SizedBox(width: 48, height: 48, child: Icon(Icons.arrow_back_rounded, color: wInk))))),
        Expanded(child: Center(child: Text(title, style: ts(26, FontWeight.w900, wInk)))), const SizedBox(width: 48)])),
      Expanded(child: body)])));
Widget group(List<Widget> k) => Container(margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: [BoxShadow(color: wInk.withAlpha(14), blurRadius: 20, offset: const Offset(0, 6))]),
    child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Column(children: [for (var i = 0; i < k.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 76, endIndent: 16), k[i]]])));
Widget navRow(BuildContext c, IconData ic, Color col, String t, Widget page, [String? sub]) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    leading: Container(width: 46, height: 46, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(14)), child: Icon(ic, color: Colors.white)),
    title: Text(t, style: ts(18, FontWeight.w800)), subtitle: sub == null ? null : Text(sub, style: ts(13, FontWeight.w600, wMuted)),
    trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black26),
    onTap: () { Sfx.play('button'); Navigator.push(c, MaterialPageRoute(builder: (_) => page)); });

class Shell extends StatefulWidget { const Shell({super.key}); @override State<Shell> createState() => _Shell(); }
class _Shell extends State<Shell> {
  int tab = 0;
  @override
  Widget build(BuildContext c) => Scaffold(
      body: [const Home(), const DailyScreen(embedded: true), const MeScreen()][tab],
      bottomNavigationBar: NavigationBar(selectedIndex: tab, backgroundColor: Colors.white, indicatorColor: const Color(0xFFDCE8FC),
          onDestinationSelected: (i) { Sfx.play('button'); setState(() => tab = i); },
          destinations: const [NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Main'), NavigationDestination(icon: Icon(Icons.calendar_month_rounded), label: 'Daily'), NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Me')]));
}

class MeScreen extends StatefulWidget { const MeScreen({super.key}); @override State<MeScreen> createState() => _Me(); }
class _Me extends State<MeScreen> {
  Map? me;
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/me'); if (mounted) setState(() => me = j['user']); } catch (_) {} }
  delete(BuildContext c) async {
    final ok = await showDialog<bool>(context: c, builder: (d) => AlertDialog(backgroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Delete my data?', style: ts(22, FontWeight.w900)), content: const Text('Your account, coins and progress will be erased. This cannot be undone.'),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))]));
    if (ok != true) return;
    try {
      await Api.call('POST', '/account/delete');
      Api.sp.remove('t'); Api.token = null;
      if (c.mounted) Navigator.pushAndRemoveUntil(c, MaterialPageRoute(builder: (_) => const Boot()), (r) => false);
    } catch (e) { if (c.mounted) toast(c, e); }
  }
  @override
  Widget build(BuildContext c) {
    final reg = me?['is_registered'] == true;
    return Scaffold(backgroundColor: pageBg, body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(18), margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A56C8), Color(0xFF2B7AE8)]),
          boxShadow: [BoxShadow(color: wBlue.withAlpha(70), blurRadius: 24, offset: const Offset(0, 10))]),
          child: Row(children: [
            CircleAvatar(radius: 30, backgroundColor: Colors.white.withAlpha(50), child: const Icon(Icons.person_rounded, color: Colors.white, size: 34)), const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me == null ? '...' : (reg ? '${me!['email'] ?? 'Registered player'}' : 'Guest player'), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, FontWeight.w900, Colors.white)),
              if (me != null) Text('Level ${me!['level']}  ·  ${me!['coins']} coins', style: ts(14, FontWeight.w700, Colors.white)), const SizedBox(height: 6),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: Colors.white.withAlpha(50), borderRadius: BorderRadius.circular(12)),
                  child: Text(reg ? 'Registered' : 'Guest · register to withdraw', style: ts(12, FontWeight.w800, Colors.white)))]))])),
      group([navRow(c, Icons.card_giftcard_rounded, const Color(0xFF8A5CF6), 'Refer & Earn', const ReferScreen(), 'Invite friends, earn coins'),
        navRow(c, Icons.emoji_events_rounded, gold, 'Achievements', const AchievementsScreen(), 'Your trophies')]),
      group([navRow(c, Icons.settings_rounded, blue, 'Settings', const SettingsScreen(), 'Sound, music, vibration')]),
      group([navRow(c, Icons.help_rounded, green, 'Help', const HelpScreen(), 'Questions and answers'), navRow(c, Icons.info_rounded, blue, 'About Game', const AboutScreen(), 'Version, terms, privacy')]),
      group([ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), leading: Container(width: 46, height: 46, decoration: BoxDecoration(color: red, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.delete_forever_rounded, color: Colors.white)),
          title: Text('Delete my data', style: ts(18, FontWeight.w800)), subtitle: Text('Erase account and progress', style: ts(13, FontWeight.w600, wMuted)), onTap: () => delete(c))])])));
  }
}

class SettingsScreen extends StatefulWidget { const SettingsScreen({super.key}); @override State<SettingsScreen> createState() => _Settings(); }
class _Settings extends State<SettingsScreen> {
  @override
  Widget build(BuildContext c) => subPage('Settings', ListView(padding: const EdgeInsets.all(20), children: [group([
        SwitchListTile(title: Text('Sounds', style: ts(19, FontWeight.w700)), value: Sfx.on, onChanged: (v) => setState(() => Sfx.setSfx(v))),
        SwitchListTile(title: Text('Music', style: ts(19, FontWeight.w700)), value: Sfx.musicOn, onChanged: (v) => setState(() => Sfx.setMusic(v))),
        SwitchListTile(title: Text('Vibration', style: ts(19, FontWeight.w700)), value: Sfx.vibe, onChanged: (v) => setState(() => Sfx.setVibe(v)))])]));
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  static const faq = [
    ['How do I play?', 'Tap an arrow to slide it out of the board. An arrow can leave only when nothing is in front of its head. Tapping a blocked arrow costs a heart.'],
    ['How do I get a hint?', 'Tap the bulb at the bottom of the game. It highlights an arrow you can remove right now.'],
    ['How do I earn coins?', 'Finish levels and claim your Daily reward. Coins are added to your balance after each level.'],
    ['How do I withdraw?', 'Register with your email, collect at least the minimum coins, then open Wallet and request a payout to UPI or PayPal.'],
    ['Why is my withdrawal pending?', 'Every request is checked before it is paid. This can take some time. You can see the status in Wallet under Requests.'],
    ['Why can I not collect more coins as a guest?', 'Guests can earn up to a limit. Register with your email to keep earning and to save your progress.'],
    ['How do I delete my data?', 'Go to Me, then Delete my data. If you have a pending withdrawal, wait for it to finish first.'],
  ];
  @override
  Widget build(BuildContext c) => subPage('Help', ListView(padding: const EdgeInsets.all(20), children: [group([
        for (final f in faq) ExpansionTile(shape: const Border(), collapsedShape: const Border(), title: Text(f[0], style: ts(17, FontWeight.w700)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), expandedAlignment: Alignment.centerLeft, children: [Text(f[1], style: ts(15, FontWeight.w600, muted))])])]));
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  open(String p) => launchUrl(Uri.parse('$webBase/$p'), mode: LaunchMode.externalApplication);
  @override
  Widget build(BuildContext c) => subPage('About Game', ListView(padding: const EdgeInsets.all(20), children: [
        Container(padding: const EdgeInsets.all(20), margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Row(children: [
          Container(width: 76, height: 76, decoration: BoxDecoration(color: blue, borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.north_east_rounded, color: Colors.white, size: 44)), const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('ArrowEarn', style: ts(24, FontWeight.w900)), Text('Version 4.0', style: ts(16, FontWeight.w600, muted)), Text('© 2026 ArrowEarn', style: ts(14, FontWeight.w600, muted))]))])),
        group([ListTile(title: Text('Terms of Service', style: ts(19, FontWeight.w700)), trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black26), onTap: () => open('terms')),
          ListTile(title: Text('Privacy Policy', style: ts(19, FontWeight.w700)), trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black26), onTap: () => open('privacy'))])]));
}

class AchievementsScreen extends StatefulWidget { const AchievementsScreen({super.key}); @override State<AchievementsScreen> createState() => _Ach(); }
class _Ach extends State<AchievementsScreen> {
  Map? me;
  @override
  void initState() { super.initState(); Api.call('GET', '/me').then((j) { if (mounted) setState(() => me = j['user']); }).catchError((e) { if (mounted) toast(context, e); }); }
  @override
  Widget build(BuildContext c) {
    final lvl = me?['level'] ?? 1, reg = me?['is_registered'] == true;
    final items = [['First steps', 'Complete level 1', lvl >= 2], ['Getting good', 'Reach level 5', lvl >= 5], ['Puzzle pro', 'Reach level 10', lvl >= 10],
      ['Arrow master', 'Reach level 25', lvl >= 25], ['Legend', 'Reach level 50', lvl >= 50], ['Safe and sound', 'Register your account', reg]];
    final got = items.where((i) => i[2] == true).length;
    return subPage('Achievements', ListView(padding: const EdgeInsets.all(20), children: [
      Center(child: Padding(padding: const EdgeInsets.only(bottom: 14), child: Text('$got / ${items.length} unlocked', style: ts(17, FontWeight.w700, muted)))),
      for (final i in items) Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: Row(children: [
        Icon(i[2] == true ? Icons.emoji_events_rounded : Icons.lock_outline_rounded, color: i[2] == true ? gold : Colors.black26, size: 36), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${i[0]}', style: ts(18, FontWeight.w800)), Text('${i[1]}', style: ts(14, FontWeight.w600, muted))])),
        if (i[2] == true) const Icon(Icons.check_circle_rounded, color: green)]))]));
  }
}

class ReferScreen extends StatefulWidget { const ReferScreen({super.key}); @override State<ReferScreen> createState() => _Refer(); }
class _Refer extends State<ReferScreen> {
  Map? d; final codeCtl = TextEditingController(); bool busy = false;
  @override
  void initState() { super.initState(); load(); }
  load() async { try { final j = await Api.call('GET', '/referral'); if (mounted) setState(() => d = j); } catch (e) { if (mounted) toast(context, e); } }
  apply() async {
    setState(() => busy = true);
    try { final j = await Api.call('POST', '/referral/apply', {'code': codeCtl.text.trim()}); if (mounted) toast(context, j['message']); codeCtl.clear(); await load(); }
    catch (e) { if (mounted) toast(context, e); }
    if (mounted) setState(() => busy = false);
  }
  Widget stat(String v, String l) => Expanded(child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [Text(v, style: ts(24, FontWeight.w900)), Text(l, style: ts(13, FontWeight.w600, muted))])));
  @override
  Widget build(BuildContext c) {
    if (d == null) return subPage('Refer & Earn', const Center(child: CircularProgressIndicator()));
    final reg = d!['is_registered'] == true, code = d!['code'], lvl = d!['level'], friends = d!['friends'] as List;
    final share = Uri.encodeComponent(d!['share_text'].toString());
    return subPage('Refer & Earn', ListView(padding: const EdgeInsets.all(20), children: [
      Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1A56C8), Color(0xFF2B7AE8)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.groups_rounded, color: Colors.white, size: 40), const SizedBox(height: 8),
            Text('Invite friends, earn coins', style: ts(24, FontWeight.w900, Colors.white)), const SizedBox(height: 6),
            Text('You get +${d!['referrer_reward']} coins and your friend gets +${d!['friend_reward']} coins when they register and reach level $lvl.', style: ts(15, FontWeight.w600, Colors.white))])),
      const SizedBox(height: 16),
      if (!reg) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Column(children: [
        Text('Register to get your referral code', style: ts(17, FontWeight.w800), textAlign: TextAlign.center), const SizedBox(height: 12),
        bigBtn('Register', () async { await showDialog(context: c, builder: (_) => const Register()); load(); })]))
      else Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Column(children: [
        Text('Your code', style: ts(14, FontWeight.w700, muted)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('$code', style: ts(34, FontWeight.w900, blue).copyWith(letterSpacing: 4)),
          IconButton(onPressed: () { Clipboard.setData(ClipboardData(text: '$code')); toast(context, 'Code copied'); }, icon: const Icon(Icons.copy_rounded, color: blue))]),
        const SizedBox(height: 8),
        bigBtn('Share on WhatsApp', () => launchUrl(Uri.parse('https://wa.me/?text=$share'), mode: LaunchMode.externalApplication), bg: const Color(0xFF25A244), h: 54, fs: 17)])),
      const SizedBox(height: 14),
      Row(children: [stat('${d!['total']}', 'Friends'), const SizedBox(width: 10), stat('${d!['rewarded']}', 'Rewarded'), const SizedBox(width: 10), stat('${d!['earned']}', 'Coins earned')]),
      const SizedBox(height: 14),
      if (d!['referred'] != true) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Do you have a referral code?', style: ts(17, FontWeight.w800)), const SizedBox(height: 4),
        Text('Enter it now. You get +${d!['friend_reward']} coins after you register and reach level $lvl.', style: ts(14, FontWeight.w600, muted)), const SizedBox(height: 10),
        TextField(controller: codeCtl, textCapitalization: TextCapitalization.characters, maxLength: 12, decoration: const InputDecoration(hintText: 'Enter code', filled: true, border: OutlineInputBorder(borderSide: BorderSide.none))),
        bigBtn(busy ? 'Applying...' : 'Apply code', busy ? null : apply, h: 54, fs: 17)]))
      else Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Row(children: [
        Icon(d!['referred_rewarded'] == true ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, color: d!['referred_rewarded'] == true ? green : gold, size: 30), const SizedBox(width: 12),
        Expanded(child: Text(d!['referred_rewarded'] == true ? 'Your friend bonus was added to your wallet.' : 'Friend code applied. Register and reach level $lvl to get +${d!['friend_reward']} coins.', style: ts(15, FontWeight.w700)))])),
      if (friends.isNotEmpty) ...[const SizedBox(height: 18), Text('Your friends', style: ts(18, FontWeight.w900)), const SizedBox(height: 8),
        for (final f in friends) Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: Row(children: [
          Expanded(child: Text('${f['name']}', style: ts(16, FontWeight.w800))), Text(f['rewarded'] == true ? 'Rewarded' : 'Level ${f['level']} / $lvl', style: ts(14, FontWeight.w800, f['rewarded'] == true ? green : muted))]))]]));
  }
}

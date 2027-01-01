import 'ui.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'remote.dart';

void main() => runApp(const App());

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  bool? linkOk;
  bool numbers = false, ar = true, demo = false, irOk = false, useIr = false;
  int tab = 0, profile = 0;
  List profiles = [];
  List<Tv> saved = [], found = [];
  Tv? tv;
  SharedPreferences? prefs;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final navigator = GlobalKey<NavigatorState>();
  final input = TextEditingController(), ip = TextEditingController();
  String manualType = 'roku';

  String t(String a, String e) => ar ? a : e;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    profiles = jsonDecode(await rootBundle.loadString('assets/ir.json'));
    saved = [for (final j in jsonDecode(prefs!.getString('tvs') ?? '[]')) Tv(j['type'], j['host'], j['token'])];
    tv = saved.firstOrNull;
    profile = prefs!.getInt('profile') ?? 0;
    try {
      irOk = await hasIr();
      say('IR: $irOk');
    } catch (e) {
      say('IR error: $e');
    }
    useIr = irOk && tv == null;
    setState(() {});
  }

  void persist() {
    prefs?.setString('tvs', jsonEncode(saved));
    prefs?.setInt('profile', profile);
  }

  void say(String m) => messenger.currentState
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 2)));

  Future<void> run(Future<void> Function() action) async {
    HapticFeedback.lightImpact();
    if (demo) return say(t('وضع تجريبي: لم يُرسل شيء', 'Demo: nothing was sent'));
    try {
      await action();
      setState(() => linkOk = true);
      persist(); // keeps a newly issued Samsung token
    } catch (e) {
      setState(() => linkOk = false);
      say(t('تعذّر الإرسال: $e', 'Send failed: $e'));
    }
  }

  void press(String k) => run(() async {
        if (useIr) {
          if (!irOk) throw t('لا يوجد مرسل IR', 'No IR emitter');
          await sendIr(profiles[profile], k);
        } else {
          if (tv == null) throw t('اختر تلفازاً أولاً', 'Choose a TV first');
          await tv!.key(k);
        }
      });

  /// Sends power with each code set until the user says the TV reacted.
  Future<void> findCode() async {
    if (demo) return say(t('وضع تجريبي: لم يُرسل شيء', 'Demo: nothing was sent'));
    for (var i = 0; i < profiles.length; i++) {
      try {
        await sendIr(profiles[i], 'power');
      } catch (e) {
        return say('$e');
      }
      final ok = await showDialog<bool>(
        context: navigator.currentContext!,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: Text(profiles[i]['name']),
          content: Text(t('هل استجاب التلفاز؟', 'Did the TV react?')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(t('إيقاف', 'Stop'))),
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('لا، التالي', 'No, next'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('نعم', 'Yes'))),
          ],
        ),
      );
      if (ok == null) return;
      if (ok) {
        setState(() => profile = i);
        persist();
        return say(t('تم الحفظ', 'Saved'));
      }
    }
    say(t('لم يعمل أي رمز', 'No code set worked'));
  }

  Widget k(String key, {IconData? icon, String? label, double size = 58, Color? color}) =>
      RemoteKey(icon: icon, label: label, size: size, color: color, semantics: key, onTap: () => press(key));

  String status() {
    if (useIr) return t('الأشعة تحت الحمراء: إرسال دون تأكيد', 'Infrared: one-way, unconfirmed');
    if (tv == null) return t('لم تتم إضافة تلفاز', 'No TV added');
    final st = linkOk == null ? t('محفوظ، لم يُختبر', 'Saved, not checked') : linkOk! ? t('أُرسل آخر أمر', 'Last command sent') : t('تعذّر الاتصال', 'Unreachable');
    return '${tv!.type.toUpperCase()} · $st';
  }

  Widget statusPill() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: keyColor, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 8, color: linkOk == false ? Colors.redAccent : (linkOk == true || useIr) ? accent : Colors.grey),
          const SizedBox(width: 8),
          Flexible(child: Text(status(), overflow: TextOverflow.ellipsis)),
        ]),
      );

  Widget modes() => SegmentedButton<bool>(
        segments: [
          const ButtonSegment(value: false, label: Text('Wi-Fi')),
          ButtonSegment(value: true, label: const Text('IR'), enabled: irOk),
        ],
        selected: {useIr},
        onSelectionChanged: (v) => setState(() {
          useIr = v.first;
          linkOk = null;
        }),
      );

  Widget home() => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(children: [
            const SizedBox(width: 96, height: 48, child: CustomPaint(painter: CondorLogo())),
            const SizedBox(height: 8),
            const Text('CONDOR REMOTE', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 4)),
            const SizedBox(height: 16),
            statusPill(),
          ]),
          k('power', icon: Icons.power_settings_new, size: 148, color: accent),
          Column(children: [
            modes(),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: () => setState(() => tab = tv == null && !irOk ? 3 : 1),
                child: Text(tv == null && !irOk ? t('أضف تلفازاً', 'Add a TV') : t('فتح جهاز التحكم', 'Open remote')),
              ),
            ),
          ]),
        ]),
      );

  Widget rocker(String up, String down, String title) => Container(
        decoration: BoxDecoration(color: const Color(0xFF12151A), borderRadius: BorderRadius.circular(32)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          k(up, icon: Icons.add, size: 56),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(title, style: const TextStyle(fontSize: 12))),
          k(down, icon: Icons.remove, size: 56),
        ]),
      );

  Widget dpad() => LayoutBuilder(builder: (_, c) {
        final d = c.biggest.shortestSide.clamp(160.0, 260.0);
        final b = d * .28;
        return Center(
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF12151A),
              border: Border.all(color: accent.withOpacity(.35)),
              boxShadow: [BoxShadow(color: accent.withOpacity(.14), blurRadius: 36)],
            ),
            child: Stack(children: [
              Align(alignment: const Alignment(0, -.94), child: k('up', icon: Icons.keyboard_arrow_up, size: b)),
              Align(alignment: const Alignment(0, .94), child: k('down', icon: Icons.keyboard_arrow_down, size: b)),
              Align(alignment: const Alignment(-.94, 0), child: k('left', icon: Icons.keyboard_arrow_left, size: b)),
              Align(alignment: const Alignment(.94, 0), child: k('right', icon: Icons.keyboard_arrow_right, size: b)),
              Center(child: k('ok', label: 'OK', size: d * .34, color: accent)),
            ]),
          ),
        );
      });

  Widget keypad() => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(children: [
            for (final line in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['0']])
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final n in line) Padding(padding: const EdgeInsets.all(6), child: k(n, label: n, size: 64)),
              ]),
          ]),
        ),
      );

  Widget remote() => Directionality(
        textDirection: TextDirection.ltr, // a physical remote never mirrors
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(children: [
            Row(children: [
              k('power', icon: Icons.power_settings_new, size: 52, color: Colors.redAccent),
              const SizedBox(width: 8),
              Expanded(child: Center(child: statusPill())),
              const SizedBox(width: 8),
              k('mute', icon: Icons.volume_off, size: 52),
            ]),
            const SizedBox(height: 8),
            modes(),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: numbers
                    ? KeyedSubtree(key: const ValueKey('n'), child: keypad())
                    : Row(key: const ValueKey('d'), children: [rocker('volUp', 'volDown', 'VOL'), Expanded(child: dpad()), rocker('chUp', 'chDown', 'CH')]),
              ),
            ),
            row([k('back', icon: Icons.arrow_back), k('home', icon: Icons.home_outlined), k('menu', icon: Icons.menu), k('play', icon: Icons.play_arrow)]),
            TextButton.icon(
              onPressed: () => setState(() => numbers = !numbers),
              icon: Icon(numbers ? Icons.gamepad_outlined : Icons.dialpad),
              label: Text(numbers ? t('الأسهم', 'Arrows') : t('الأرقام', 'Numbers')),
            ),
          ]),
        ),
      );

  Widget row(List<Widget> c) => Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: c);

  Widget pad() => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(
            controller: input,
            decoration: InputDecoration(labelText: t('اكتب على التلفاز (Wi-Fi)', 'Type on TV (Wi-Fi)')),
            onSubmitted: (s) => run(() async {
              if (tv == null) throw t('اختر تلفازاً أولاً', 'Choose a TV first');
              await tv!.text(s);
              input.clear();
            }),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GestureDetector(
              onTap: () => press('ok'),
              onPanEnd: (d) {
                final v = d.velocity.pixelsPerSecond;
                if (v.distance < 100) return;
                press(v.dx.abs() > v.dy.abs() ? (v.dx > 0 ? 'right' : 'left') : (v.dy > 0 ? 'down' : 'up'));
              },
              child: Card(child: Center(child: Text(t('اسحب للتنقل، وانقر للاختيار', 'Swipe to move, tap to select')))),
            ),
          ),
        ]),
      );

  void choose(Tv d) => setState(() {
        saved.removeWhere((x) => x.host == d.host);
        saved.insert(0, d);
        tv = d;
        linkOk = null;
        useIr = false;
        tab = 1;
        persist();
      });

  Widget tile(Tv d) => ListTile(leading: const Icon(Icons.tv), title: Text(d.type), subtitle: Text(d.host), onTap: () => choose(d));

  Widget devices() => ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('المحفوظة', 'Saved')),
        ...saved.map(tile),
        FilledButton(
          onPressed: () async {
            say(t('جارٍ البحث…', 'Searching…'));
            try {
              final r = await discover();
              setState(() => found = r);
              if (r.isEmpty) say(t('لم يُعثر على تلفاز. أدخل عنوان IP', 'No TV found. Enter its IP'));
            } catch (e) {
              say('$e');
            }
          },
          child: Text(t('بحث في الشبكة', 'Scan network')),
        ),
        ...found.map(tile),
        DropdownButton<String>(
          value: manualType,
          isExpanded: true,
          items: const [DropdownMenuItem(value: 'roku', child: Text('Roku')), DropdownMenuItem(value: 'samsung', child: Text('Samsung')), DropdownMenuItem(value: 'lg', child: Text('LG webOS'))],
          onChanged: (v) => setState(() => manualType = v!),
        ),
        TextField(controller: ip, decoration: const InputDecoration(labelText: 'IP'), keyboardType: TextInputType.url),
        TextButton(
          onPressed: () {
            if (ip.text.trim().isNotEmpty) choose(Tv(manualType, ip.text.trim()));
          },
          child: Text(t('إضافة', 'Add')),
        ),
      ]);

  Widget settings() => ListView(padding: const EdgeInsets.all(16), children: [
        SwitchListTile(title: const Text('العربية'), value: ar, onChanged: (v) => setState(() => ar = v)),
        SwitchListTile(title: Text(t('وضع تجريبي', 'Demo mode')), value: demo, onChanged: (v) => setState(() => demo = v)),
        const Divider(),
        Text(irOk
            ? t('اختر رمز IR، ثم اضغط «تجربة». إن استجاب التلفاز فأبقِ الاختيار.', 'Pick a code set and press Test. Keep it if the TV reacts.')
            : t('هذا الهاتف لا يدعم IR', 'This phone has no IR emitter')),
        FilledButton(onPressed: irOk ? findCode : null, child: Text(t('ابحث عن الرمز المناسب', 'Find my code'))),
        for (var i = 0; i < profiles.length; i++)
          ListTile(
            title: Text(profiles[i]['name']),
            leading: Icon(i == profile ? Icons.radio_button_checked : Icons.radio_button_off),
            onTap: () => setState(() {
              profile = i;
              persist();
            }),
            trailing: TextButton(
              onPressed: !irOk ? null : () {
                setState(() => profile = i);
                persist();
                run(() => sendIr(profiles[i], 'power'));
              },
              child: Text(t('تجربة', 'Test')),
            ),
          ),
      ]);

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messenger,
        navigatorKey: navigator,
        theme: condorTheme,
        builder: (_, child) => Directionality(textDirection: ar ? TextDirection.rtl : TextDirection.ltr, child: child!),
        home: Scaffold(
          body: SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .03), end: Offset.zero).animate(a), child: w)),
              child: KeyedSubtree(key: ValueKey(tab), child: [home, remote, pad, devices, settings][tab]()),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [
              NavigationDestination(icon: const Icon(Icons.home_outlined), label: t('الرئيسية', 'Home')),
              NavigationDestination(icon: const Icon(Icons.settings_remote), label: t('التحكم', 'Remote')),
              NavigationDestination(icon: const Icon(Icons.touch_app), label: t('اللمس', 'Touchpad')),
              NavigationDestination(icon: const Icon(Icons.tv), label: t('الأجهزة', 'Devices')),
              NavigationDestination(icon: const Icon(Icons.settings), label: t('الإعدادات', 'Settings')),
            ],
          ),
        ),
      );
}

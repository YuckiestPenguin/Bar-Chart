import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'model/chart.dart';
import 'state/chart_controller.dart';
import 'state/settings.dart';
import 'theme/app_theme.dart';
import 'widgets/chart_view.dart';
import 'widgets/pad.dart';
import 'widgets/paper.dart';
import 'widgets/radial.dart';
import 'widgets/top_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const NnsApp(),
  ));
}

class NnsApp extends ConsumerWidget {
  const NnsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      title: 'NNS Chart',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      // The look is injected above the Navigator so dialogs, sheets, and the
      // settings route — which build in the overlay, not under `home` — can
      // still read it. It is also the first place with a MediaQuery, which is
      // what ThemeMode.system needs to resolve against.
      builder: (context, child) {
        final palette =
            settings.paletteFor(MediaQuery.platformBrightnessOf(context));
        return ChartLook(
          palette: palette,
          font: settings.font,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const ChartScreen(),
    );
  }
}

class ChartScreen extends ConsumerStatefulWidget {
  const ChartScreen({super.key});

  @override
  ConsumerState<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends ConsumerState<ChartScreen> {
  final _scroll = ScrollController();
  final _focus = FocusNode();

  // Held directly rather than read from `ref` on the way out — `ref` is already
  // gone by the time dispose runs.
  late final RadialController _radial = ref.read(radialProvider);

  // Keyboard hold-to-radial state.
  Timer? _keyHold;
  String? _keyChordId;
  int? _keyDegree;

  @override
  void initState() {
    super.initState();
    _radial.addListener(_onRadial);
    HardwareKeyboard.instance.addHandler(_onKeyGlobal);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKeyGlobal);
    _radial.removeListener(_onRadial);
    _keyHold?.cancel();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Chart entry is app-global rather than focus-scoped: there is only one
  /// chart screen, and a stray tap must never quietly disarm the keyboard.
  ///
  /// It does have to stand down whenever something is on top of the chart —
  /// the settings page, a dialog, a sheet — or typing on those routes writes
  /// chords into the chart behind them. Same for a live text field.
  bool _onKeyGlobal(KeyEvent e) {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return false;
    }
    return _onKey(_focus, e) == KeyEventResult.handled;
  }

  void _onRadial() {
    if (mounted) setState(() {});
  }

  /// Follows entry down the page, but only when the user is already looking at
  /// the bottom — never yanks the view out from under someone reading up top.
  void _followTail() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.maxScrollExtent - pos.pixels > 260) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final radial = ref.read(radialProvider);
    ref.listen(chartProvider, (_, _) => _followTail());

    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        child: MouseRegion(
          // Desktop: once the radial is open the pointer drives selection even
          // when no button is down (the key-hold case).
          onHover: (e) {
            if (radial.isOpen) radial.move(e.position);
          },
          child: PaperBackground(
            palette: ChartLook.of(context).palette,
            child: Stack(
              children: [
                Column(
                  children: [
                    const TopBar(),
                    Expanded(child: ChartView(scrollController: _scroll)),
                    const Pad(),
                  ],
                ),
                RadialOverlay(controller: radial),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Keyboard layer (web + desktop) ──────────────────────────────────────

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    // OS key repeat would machine-gun chords into the chart.
    if (e is KeyRepeatEvent) return KeyEventResult.handled;

    final chart = ref.read(chartProvider.notifier);
    final radial = ref.read(radialProvider);
    final settings = ref.read(settingsProvider);
    final key = e.logicalKey;

    if (e is KeyUpEvent) {
      if (_keyDegree != null && _digit(key) == _keyDegree) {
        _keyHold?.cancel();
        _keyHold = null;
        _keyDegree = null;
        if (radial.isOpen) radial.release();
      }
      return KeyEventResult.ignored;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;

    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (key == LogicalKeyboardKey.escape) {
      radial.cancel();
      _keyHold?.cancel();
      _keyDegree = null;
      return KeyEventResult.handled;
    }

    if (radial.isOpen) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        radial.keySelect(RadialKind.quality, -1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.arrowUp) {
        radial.keySelect(RadialKind.quality, 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        radial.keySelect(RadialKind.mark, 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus) {
        radial.toggleAccidental('b');
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.equal) {
        radial.toggleAccidental('#');
        return KeyEventResult.handled;
      }
    }

    final degree = _digit(key);
    if (degree != null) {
      // Insert immediately so typing never lags, then let a held key reopen
      // the radial on the chord that was just written.
      final chord = ChartChord.degree(degree);
      chart.insert(chord);
      _keyChordId = chord.id;
      _keyDegree = degree;
      _keyHold?.cancel();
      _keyHold = Timer(Duration(milliseconds: settings.holdMs), () {
        if (!mounted) return;
        final size = MediaQuery.sizeOf(context);
        radial.haptics = settings.haptics;
        radial.open(
          RadialRequest(
            center: Offset(size.width / 2, size.height * 0.42),
            hubLabel: '$degree',
            degree: degree,
            quality: kDefaultQuality[degree] ?? '',
            onCommit: (r) {
              final id = _keyChordId;
              if (id == null) return;
              if (r.accidental != null) chart.setAccidental(id, r.accidental!);
              if (r.quality != null) chart.setQuality(id, r.quality!);
              if (r.mark != null) chart.setMark(id, r.mark!);
            },
          ),
          size,
        );
      });
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0 ||
        e.character == '%') {
      chart.insert(ChartChord.repeat());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      shift ? chart.newSection() : chart.closeBar();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.backspace) {
      chart.undo();
      return KeyEventResult.handled;
    }

    // Post-hoc modifiers on the chord just written.
    final last = chart.lastChord;
    if (last == null || last.isRepeat) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.arrowUp) {
      chart.setQuality(last.id, last.isMinorish ? 'm7' : '7');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      chart.setQuality(last.id, last.quality == '' ? 'm' : '');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      chart.nudgeDegree(last.id, -1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      chart.nudgeDegree(last.id, 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus) {
      chart.setAccidental(last.id, last.accidental == 'b' ? '' : 'b');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.equal) {
      chart.setAccidental(last.id, last.accidental == '#' ? '' : '#');
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  static final _digits = <LogicalKeyboardKey, int>{
    LogicalKeyboardKey.digit1: 1,
    LogicalKeyboardKey.digit2: 2,
    LogicalKeyboardKey.digit3: 3,
    LogicalKeyboardKey.digit4: 4,
    LogicalKeyboardKey.digit5: 5,
    LogicalKeyboardKey.digit6: 6,
    LogicalKeyboardKey.digit7: 7,
    LogicalKeyboardKey.numpad1: 1,
    LogicalKeyboardKey.numpad2: 2,
    LogicalKeyboardKey.numpad3: 3,
    LogicalKeyboardKey.numpad4: 4,
    LogicalKeyboardKey.numpad5: 5,
    LogicalKeyboardKey.numpad6: 6,
    LogicalKeyboardKey.numpad7: 7,
  };

  int? _digit(LogicalKeyboardKey key) => _digits[key];
}

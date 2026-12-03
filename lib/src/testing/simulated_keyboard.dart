import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Supported primary text keyboard layouts for [SimulatedKeyboardOverlay].
enum SimulatedKeyboardLocale { english, korean }

/// Active virtual keyboard key layout inferred from `TextInput.setClient`.
enum SimulatedKeyboardLayout { text, numeric, decimal }

/// Intercepts `SystemChannels.textInput` calls during headless scenario
/// rendering so [SimulatedKeyboardOverlay] can animate an on-screen keyboard
/// and synchronize `tester.view.viewInsets` with real `TextField` focus changes.
class SimulatedKeyboardController extends ChangeNotifier {
  bool _visible = false;
  SimulatedKeyboardLayout _layout = SimulatedKeyboardLayout.text;

  bool get visible => _visible;
  SimulatedKeyboardLayout get layout => _layout;

  /// Installs the `SystemChannels.textInput` mock handler.
  /// Call [uninstall] in `addTearDown`.
  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, _handleCall);
  }

  /// Removes the `SystemChannels.textInput` mock handler.
  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, null);
  }

  Future<dynamic> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'TextInput.setClient':
        final args = call.arguments;
        if (args is List && args.length >= 2 && args[1] is Map) {
          final config = args[1] as Map;
          final inputType = config['inputType'];
          if (inputType is Map) {
            final name = inputType['name'] as String?;
            final decimal = inputType['decimal'] == true;
            final nextLayout = switch (name) {
              'TextInputType.number' =>
                decimal
                    ? SimulatedKeyboardLayout.decimal
                    : SimulatedKeyboardLayout.numeric,
              _ => SimulatedKeyboardLayout.text,
            };
            if (_layout != nextLayout) {
              _layout = nextLayout;
              notifyListeners();
            }
          }
        }
        return null;
      case 'TextInput.show':
        if (!_visible) {
          _visible = true;
          notifyListeners();
        }
        return null;
      case 'TextInput.hide':
      case 'TextInput.clearClient':
        if (_visible) {
          _visible = false;
          notifyListeners();
        }
        return null;
      default:
        return null;
    }
  }
}

/// Renders an animated iOS-style virtual keyboard at the bottom of the stage
/// and reports each frame's logical inset height via [onInsetChanged] so
/// `tester.view.viewInsets` (and `Scaffold.resizeToAvoidBottomInset` /
/// `EditableText` auto-scroll) behave like a real device.
class SimulatedKeyboardOverlay extends StatefulWidget {
  final SimulatedKeyboardController controller;
  final SimulatedKeyboardLocale locale;
  final double keyboardHeight;
  final double bottomSafeArea;
  final Duration animationDuration;
  final String? fontFamily;
  final ValueChanged<double> onInsetChanged;
  final Widget child;

  const SimulatedKeyboardOverlay({
    super.key,
    required this.controller,
    required this.onInsetChanged,
    required this.child,
    this.locale = SimulatedKeyboardLocale.english,
    this.keyboardHeight = 291,
    this.bottomSafeArea = 34,
    this.animationDuration = const Duration(milliseconds: 260),
    this.fontFamily,
  });

  @override
  State<SimulatedKeyboardOverlay> createState() =>
      _SimulatedKeyboardOverlayState();
}

class _SimulatedKeyboardOverlayState extends State<SimulatedKeyboardOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _curved;
  double _lastReportedInset = -1;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _curved = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
    _anim.addListener(_syncInset);
    widget.controller.addListener(_onKeyboardStateChanged);
    if (widget.controller.visible) {
      _anim.forward();
    }
  }

  void _onKeyboardStateChanged() {
    if (!mounted) return;
    if (widget.controller.visible) {
      _anim.forward();
    } else {
      _anim.reverse();
    }
    setState(() {});
  }

  void _syncInset() {
    final inset = widget.keyboardHeight * _curved.value;
    if ((inset - _lastReportedInset).abs() > 0.1 || inset == 0.0) {
      _lastReportedInset = inset;
      widget.onInsetChanged(inset);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onKeyboardStateChanged);
    _anim.removeListener(_syncInset);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          AnimatedBuilder(
            animation: _curved,
            builder: (context, _) {
              final value = _curved.value;
              if (value <= 0.001) return const SizedBox.shrink();
              final visibleHeight = widget.keyboardHeight * value;
              return Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: visibleHeight,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: widget.keyboardHeight,
                    maxHeight: widget.keyboardHeight,
                    child: IgnorePointer(
                      child: _MockIosKeyboard(
                        locale: widget.locale,
                        layout: widget.controller.layout,
                        height: widget.keyboardHeight,
                        bottomSafeArea: widget.bottomSafeArea,
                        fontFamily: widget.fontFamily,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MockIosKeyboard extends StatelessWidget {
  final SimulatedKeyboardLocale locale;
  final SimulatedKeyboardLayout layout;
  final double height;
  final double bottomSafeArea;
  final String? fontFamily;

  const _MockIosKeyboard({
    required this.locale,
    required this.layout,
    required this.height,
    required this.bottomSafeArea,
    required this.fontFamily,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFD1D5DB),
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          color: Color(0xFFE5E7EB),
          border: Border(top: BorderSide(color: Color(0xFFD1D5DB), width: 0.5)),
        ),
        padding: EdgeInsets.only(
          left: 4,
          right: 4,
          top: 8,
          bottom: math.max(8, bottomSafeArea * 0.45),
        ),
        child: Column(
          children: [
            Expanded(
              child: switch (layout) {
                SimulatedKeyboardLayout.text => _TextKeyboardBody(
                  locale: locale,
                  fontFamily: fontFamily,
                ),
                SimulatedKeyboardLayout.numeric => _NumericKeyboardBody(
                  showDecimal: false,
                  fontFamily: fontFamily,
                ),
                SimulatedKeyboardLayout.decimal => _NumericKeyboardBody(
                  showDecimal: true,
                  fontFamily: fontFamily,
                ),
              },
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(Icons.language, size: 22, color: Color(0xFF4B5563)),
                  Icon(Icons.mic_none, size: 22, color: Color(0xFF4B5563)),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 134,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFF1F2937),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextKeyboardBody extends StatelessWidget {
  final SimulatedKeyboardLocale locale;
  final String? fontFamily;

  const _TextKeyboardBody({required this.locale, required this.fontFamily});

  static const _koRow1 = ['ㅂ', 'ㅈ', 'ㄷ', 'ㄱ', 'ㅅ', 'ㅛ', 'ㅕ', 'ㅑ', 'ㅐ', 'ㅔ'];
  static const _koRow2 = ['ㅁ', 'ㄴ', 'ㅇ', 'ㄹ', 'ㅎ', 'ㅗ', 'ㅓ', 'ㅏ', 'ㅣ'];
  static const _koRow3 = ['ㅋ', 'ㅌ', 'ㅊ', 'ㅍ', 'ㅠ', 'ㅜ', 'ㅡ'];

  static const _enRow1 = ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'];
  static const _enRow2 = ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'];
  static const _enRow3 = ['z', 'x', 'c', 'v', 'b', 'n', 'm'];

  @override
  Widget build(BuildContext context) {
    final isKorean = locale == SimulatedKeyboardLocale.korean;
    final row1 = isKorean ? _koRow1 : _enRow1;
    final row2 = isKorean ? _koRow2 : _enRow2;
    final row3 = isKorean ? _koRow3 : _enRow3;
    final spaceLabel = isKorean ? '스페이스' : 'space';

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              for (final k in row1)
                Expanded(
                  child: _KeyCap(label: k, fontFamily: fontFamily),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final k in row2)
                  Expanded(
                    child: _KeyCap(label: k, fontFamily: fontFamily),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            children: [
              const SizedBox(
                width: 42,
                child: _KeyCap(
                  icon: Icons.arrow_upward,
                  backgroundColor: Color(0xFFD1D5DB),
                ),
              ),
              const SizedBox(width: 4),
              for (final k in row3)
                Expanded(
                  child: _KeyCap(label: k, fontFamily: fontFamily),
                ),
              const SizedBox(width: 4),
              const SizedBox(
                width: 42,
                child: _KeyCap(
                  icon: Icons.backspace_outlined,
                  backgroundColor: Color(0xFFD1D5DB),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            children: [
              SizedBox(
                width: 78,
                child: _KeyCap(
                  label: '123',
                  fontSize: 15,
                  fontFamily: fontFamily,
                  backgroundColor: const Color(0xFFD1D5DB),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _KeyCap(
                  label: spaceLabel,
                  fontSize: 14,
                  fontFamily: fontFamily,
                ),
              ),
              const SizedBox(width: 4),
              const SizedBox(
                width: 82,
                child: _KeyCap(
                  icon: Icons.check,
                  backgroundColor: Color(0xFF0A84FF),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NumericKeyboardBody extends StatelessWidget {
  final bool showDecimal;
  final String? fontFamily;

  const _NumericKeyboardBody({
    required this.showDecimal,
    required this.fontFamily,
  });

  @override
  Widget build(BuildContext context) {
    Widget numRow(List<String> keys) => Expanded(
      child: Row(
        children: [
          for (final k in keys)
            Expanded(
              child: _KeyCap(label: k, fontSize: 22, fontFamily: fontFamily),
            ),
        ],
      ),
    );

    return Column(
      children: [
        numRow(['1', '2', '3']),
        const SizedBox(height: 7),
        numRow(['4', '5', '6']),
        const SizedBox(height: 7),
        numRow(['7', '8', '9']),
        const SizedBox(height: 7),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: showDecimal
                    ? _KeyCap(
                        label: '.',
                        fontSize: 24,
                        fontFamily: fontFamily,
                        backgroundColor: Colors.transparent,
                        elevated: false,
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: _KeyCap(
                  label: '0',
                  fontSize: 22,
                  fontFamily: fontFamily,
                ),
              ),
              const Expanded(
                child: _KeyCap(
                  icon: Icons.backspace_outlined,
                  backgroundColor: Colors.transparent,
                  elevated: false,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KeyCap extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final double fontSize;
  final String? fontFamily;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool elevated;

  const _KeyCap({
    this.label,
    this.icon,
    this.fontSize = 18,
    this.fontFamily,
    this.backgroundColor = Colors.white,
    this.foregroundColor = const Color(0xFF111827),
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(6),
          boxShadow: elevated
              ? const [
                  BoxShadow(
                    color: Color(0x33000000),
                    offset: Offset(0, 1),
                    blurRadius: 0.5,
                  ),
                ]
              : null,
        ),
        child: Center(
          child: icon != null
              ? Icon(icon, size: 19, color: foregroundColor)
              : Text(
                  label ?? '',
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w400,
                    color: foregroundColor,
                  ),
                ),
        ),
      ),
    );
  }
}

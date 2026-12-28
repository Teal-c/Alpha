import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/around.dart';
import '../core/profiles.dart';
import 'code_pad.dart';
import 'phone/phone.dart';
import 'press.dart';
import 'alpha_theme.dart';
import 'widgets/avatar.dart';

/// Who watches: before anything else, when there are several.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({
    super.key,
    required this.profiles,
    required this.server,
    required this.onChosen,
  });

  final Profiles profiles;

  /// Where a forgotten code is changed.
  final Uri server;
  final ValueChanged<Profile> onChosen;

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  bool get _phone => Phone.of(context);
  double get _tile => _phone ? 156 : 200;

  final _keys = FocusNode(debugLabel: 'profiles');
  late String _chosen = widget.profiles.last.id;
  int _columns = 1;
  bool _asking = false;

  /// Hidden before a choice is made, it is like closed.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: widget.profiles.stay);
    // The page that was here before may still hold the keys.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _keys.dispose();
    super.dispose();
  }

  Future<void> _open(Profile profile) async {
    if (_asking) return;
    setState(() => _chosen = profile.id);
    _asking = true;
    var allowed = true;
    for (final lock in widget.profiles.locksOf(profile)) {
      allowed = mounted &&
          await askCode(
            context,
            widget.profiles,
            lock,
            widget.server,
            reason: lock.id == profile.id
                ? 'Pour ouvrir ce profil.'
                : 'Pour quitter ce profil.',
          );
      if (!allowed) break;
    }
    _asking = false;
    if (allowed && mounted && widget.profiles.has(profile.id)) {
      widget.onChosen(profile);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final all = widget.profiles.all;
    final held = event is KeyRepeatEvent;
    final index = max(0, all.indexWhere((p) => p.id == _chosen));
    final next = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => around(index, -1, all.length, held: held),
      LogicalKeyboardKey.arrowRight => around(index, 1, all.length, held: held),
      LogicalKeyboardKey.arrowUp when index >= _columns => index - _columns,
      LogicalKeyboardKey.arrowDown
          when index ~/ _columns < (all.length - 1) ~/ _columns =>
        min(index + _columns, all.length - 1),
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowDown => index,
      _ => null,
    };
    if (next != null) {
      setState(() => _chosen = all[next].id);
      return KeyEventResult.handled;
    }
    if (!Press.isOk(event.logicalKey)) return KeyEventResult.ignored;
    if (!held) unawaited(_open(all[index]));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: ListenableBuilder(
            listenable: widget.profiles,
            builder: (_, _) => LayoutBuilder(
              builder: (_, size) => _page(size.maxWidth),
            ),
          ),
        ),
      );

  Widget _page(double width) {
    final all = widget.profiles.all;
    if (!widget.profiles.has(_chosen)) _chosen = all.first.id;
    // Two even rows rather than one full and one profile alone.
    final wanted = all.length <= 5 ? all.length : (all.length + 1) ~/ 2;
    _columns = min(wanted, max(1, (width - 40) ~/ _tile));
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Text(
              'Qui regarde ?',
              style: TextStyle(
                fontSize: _phone ? 30 : 42,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: _phone ? 32 : 44),
            SizedBox(
              width: _columns * _tile,
              child: Wrap(
                alignment: WrapAlignment.center,
                runSpacing: 28,
                children: [for (final profile in all) _face(profile)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _face(Profile profile) {
    final lit = profile.id == _chosen && !_phone;
    final locked = widget.profiles.locksOf(profile).isNotEmpty;
    return Semantics(
      button: true,
      selected: lit,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(16),
        onTap: () => unawaited(_open(profile)),
        child: SizedBox(
          width: _tile,
          child: Column(
            children: [
              AnimatedContainer(
                duration: slideTime,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 4,
                    color: lit ? Tone.lit : Colors.transparent,
                  ),
                ),
                child: Avatar(profile, size: _phone ? 104 : 124),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: lit ? FontWeight.w700 : FontWeight.w400,
                    color: lit ? Tone.text : Tone.soft,
                  ),
                ),
              ),
              SizedBox(
                height: 26,
                child: locked
                    ? const Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: Tone.soft,
                        semanticLabel: 'Code demandé',
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/library.dart';
import '../core/profiles.dart';
import '../core/settings.dart';
import '../core/storage/settings_store.dart';
import '../core/sync/access.dart';
import '../core/update/updater.dart';
import '../playback/playback.dart';
import 'phone/phone.dart';
import 'profiles_page.dart';
import 'alpha_theme.dart';
import 'sign_in_page.dart';
import 'stage_page.dart';
import 'widgets/back_key.dart';
import 'widgets/design_scale.dart';
import 'widgets/kept_image.dart';

class AlphaApp extends StatefulWidget {
  const AlphaApp({
    super.key,
    required this.store,
    required this.playback,
    this.site,
    this.deviceName,
    this.updater,
    this.touch = false,
  });

  final SettingsStore store;
  final Playback playback;

  /// Proposed at the first sign-in: see [Access.site].
  final Uri? site;

  /// In the list of devices of the account; by default the name of the PC.
  final String? deviceName;

  /// Null when this version follows no other: tests, and work in progress.
  final Updater? updater;

  /// Driven with a finger: a small screen gets the interface of a phone.
  final bool touch;

  @override
  State<AlphaApp> createState() => _AlphaAppState();
}

/// A profile and what is read for it.
typedef _Opened = ({Profile profile, SettingsStore store, Library library});

class _AlphaAppState extends State<AlphaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _profiles = Profiles(widget.store);
  late final _deviceName = widget.deviceName ?? Platform.localHostname;
  late final _access =
      Access(widget.store, device: _deviceName, given: widget.site);

  /// The account comes for the first time: the next page waits for it.
  late bool _isNew = _access.isNew;

  /// Null while Alpha asks for the account, or who watches.
  _Opened? _opened;
  Settings _settings = Settings();

  @override
  void initState() {
    super.initState();
    pictures.openIn(widget.store.folder);
    _opened = _first();
    _follow();
    Tone.wear(_opened?.profile.tone, drawn: false);
    _profiles.addListener(_wearColour);
    if (_opened != null) return;
    // The size of the text, for the first page already.
    widget.store.loadPreferences().then((saved) {
      if (mounted) setState(() => _settings = saved.settings);
    });
  }

  @override
  void dispose() {
    _profiles.removeListener(_wearColour);
    super.dispose();
  }

  /// That of the open profile, which may change here or on another device.
  void _wearColour() => Tone.wear(
        switch (_opened) {
          final opened? => _profiles.of(opened.profile.id).tone,
          null => null,
        },
      );

  /// The profile that opens by itself: none without the account.
  _Opened? _first() =>
      _access.isOpen && !_profiles.asks ? _read(_profiles.last) : null;

  /// The new versions come from the site of the account.
  void _follow() {
    if (_access.isOpen) widget.updater?.follow(_access.site!);
  }

  void _enter() {
    _follow();
    setState(() {
      _isNew = _access.isNew;
      _opened = _first();
    });
    _wearColour();
  }

  /// The account has signed this device out: nothing stays open.
  void _lock() {
    _access.lock();
    _choose();
  }

  _Opened _read(Profile profile) {
    final store = widget.store.of(profile.id);
    return (
      profile: profile,
      store: store,
      library: Library(
        store,
        picked: profile.picked,
        guarded: profile.asksToLeave,
      ),
    );
  }

  void _open(Profile profile) {
    _profiles.opened(profile.id);
    setState(() => _opened = _read(profile));
    _wearColour();
  }

  /// The open profile is closed, its files written.
  void _choose() {
    final before = _opened?.library;
    _navigator.currentState?.popUntil((route) => route.isFirst);
    // Those of a profile removed meanwhile.
    _profiles.clean();
    setState(() {
      _settings = before?.settings ?? _settings;
      _isNew = false;
      _opened = _first();
    });
    _wearColour();
    // Its page still listens to it until the next one is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => before?.dispose());
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: _navigator,
        title: 'Alpha',
        debugShowCheckedModeBanner: false,
        theme: alphaTheme(),
        builder: (context, child) => ListenableBuilder(
          listenable: Listenable.merge([_opened?.library]),
          builder: (context, _) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                (_opened?.library.settings ??
                        _settings)[Setting.textPercent] /
                    100,
              ),
            ),
            child: PhoneScope(
              touch: widget.touch,
              child: Platform.isAndroid
                  ? BackKey(
                      navigator: _navigator,
                      child: DesignScale(child: child!),
                    )
                  : child!,
            ),
          ),
        ),
        home: switch (_opened) {
          null when !_access.isOpen =>
            SignInPage(access: _access, onOpened: _enter),
          null => ProfilesPage(
              profiles: _profiles,
              server: _access.site!,
              onChosen: _open,
            ),
          final opened => StagePage(
              key: ObjectKey(opened.library),
              library: opened.library,
              store: opened.store,
              profiles: _profiles,
              profile: opened.profile,
              onLeft: _choose,
              onLocked: _lock,
              isNew: _isNew,
              playback: widget.playback,
              accountServer: _access.site!,
              deviceName: _deviceName,
              updater: widget.updater,
            ),
        },
      );
}

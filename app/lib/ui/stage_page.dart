import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/agenda.dart';
import '../core/catalogue.dart';
import '../core/library.dart';
import '../core/models/programme.dart';
import '../core/profiles.dart';
import '../core/settings.dart';
import '../core/storage/settings_store.dart';
import '../core/sync/account_sync.dart';
import '../core/update/updater.dart';
import '../playback/one_place.dart';
import '../playback/playback.dart';
import '../playback/viewing.dart';
import 'account_dialog.dart';
import 'code_pad.dart';
import 'layers/band_layer.dart';
import 'layers/catalogue_layer.dart';
import 'layers/channel_wall.dart';
import 'layers/channels_layer.dart';
import 'layers/guide_grid.dart';
import 'layers/guide_layer.dart';
import 'layers/history_layer.dart';
import 'layers/home_layer.dart';
import 'layers/home_rows.dart';
import 'layers/reminders_layer.dart';
import 'layers/search_layer.dart';
import 'options/channel_options.dart';
import 'options/options_panel.dart';
import 'options/profile_options.dart';
import 'options/settings_options.dart';
import 'one_place_panels.dart';
import 'phone/phone.dart';
import 'phone/phone_bar.dart';
import 'phone/phone_channels.dart';
import 'phone/phone_controls.dart';
import 'phone/phone_pages.dart';
import 'phone/phone_picture.dart';
import 'phone/phone_programmes.dart';
import 'phone/phone_stage.dart';
import 'alpha_theme.dart';
import 'source_dialog.dart';
import 'stage_keys.dart';
import 'stage_menus.dart';
import 'transport.dart';
import 'update_dialog.dart';
import 'update_offer.dart';
import 'widgets/account_wait.dart';
import 'widgets/main_menu.dart';
import 'widgets/pane.dart';
import 'widgets/picture.dart';
import 'widgets/reminder_banner.dart';
import 'widgets/welcome.dart';

/// The picture fills the window; everything else comes over it.
class StagePage extends StatefulWidget {
  const StagePage({
    super.key,
    required this.library,
    required this.store,
    required this.profiles,
    required this.profile,
    required this.onLeft,
    required this.onLocked,
    required this.isNew,
    required this.playback,
    required this.accountServer,
    required this.deviceName,
    this.updater,
  });

  final Library library;
  final SettingsStore store;
  final Profiles profiles;

  /// The one that is open.
  final Profile profile;

  /// This profile is closed: another one may open.
  final VoidCallback onLeft;

  /// Closed too, but the account must be opened again first.
  final VoidCallback onLocked;

  /// The account comes to this device for the first time.
  final bool isNew;
  final Playback playback;
  final Uri accountServer;
  final String deviceName;
  final Updater? updater;

  @override
  State<StagePage> createState() => _StagePageState();
}

class _StagePageState extends State<StagePage> with StageKeys {
  static const _numberTime = Duration(milliseconds: 1500);

  /// Back after this long, someone else may be there.
  static const _longAway = Duration(minutes: 30);

  final _keys = FocusNode(debugLabel: 'stage');
  late final Timer _clock;
  late final AppLifecycleListener _lifecycle;
  Timer? _infoTimer;
  Timer? _numberTimer;
  @override
  StageLayer layer = StageLayer.none;
  BandRow _bandRow = BandRow.transport;

  /// Each opening is a new band, which takes the keys again.
  int _bandTurn = 0;

  /// How far the groups and the menu push the page with a small picture.
  double _shift = 0;
  bool _infos = false;
  bool _mouse = false;
  DateTime? _hiddenAt;
  bool _leaving = false;

  /// The interface of a phone, and the phone on its side.
  bool _phone = false;
  bool _wide = false;
  bool _wasFull = false;

  /// On a phone, the programmes are beside the channels.
  bool _programmes = false;

  /// The window has one, whoever watches.
  static bool _fullscreen = false;
  String _number = '';
  @override
  Plan? reminder;

  /// The title whose page is open in the catalogue.
  VideoTitle? _title;

  /// The page it was chosen on, to go back to.
  StageLayer? _titleFrom;

  /// What was chosen in the history.
  String? _fromHistory;

  final _homePlace = HomePlace();

  /// The questions of the opening were asked.
  bool _started = false;
  late final _offer = UpdateOffer(
    widget.updater,
    mayShow: () =>
        mounted &&
        _started &&
        !_leaving &&
        layer == StageLayer.home &&
        (ModalRoute.of(context)?.isCurrent ?? false),
    show: () => _update(unasked: true),
  );

  Library get library => widget.library;
  Playback get playback => widget.playback;
  Settings get settings => library.settings;
  Profiles get profiles => widget.profiles;

  /// As it is now: its name, code and groups may change while it is open.
  Profile get _profile => profiles.of(widget.profile.id);

  /// Before the account has come: it says who may watch, and what.
  late bool _waiting = widget.isNew;

  /// Its first arrival is still to be looked at.
  late bool _isNew = widget.isNew;

  /// Whether this device already asked who watches before that.
  late final bool _asked;

  /// Only the ticked groups are shown, and none is.
  bool get _nothingPicked => library.picked && library.pickedGroups.isEmpty;

  @override
  bool get empty =>
      _waiting || library.sources.isEmpty || _nothingPicked;

  /// Nothing to see yet, and the page says why.
  bool get _bare => _waiting || empty && !library.loading;
  bool _hadNothing = false;

  @override
  late final viewing = Viewing(
    library: library,
    playback: playback,
    store: widget.store,
    profiles: profiles,
    accountServer: widget.accountServer,
    deviceName: widget.deviceName,
    onReminder: (plan) {
      if (mounted) setState(() => reminder = plan);
    },
    onVideoStarted: () {
      open(StageLayer.none);
      showInfos();
    },
    onVideoFinished: _leaveVideo,
  );
  late final _catalogue = viewing.catalogue;
  late final _agenda = viewing.agenda;
  late final ChannelActions _actions = ChannelActions(
    library: library,
    agenda: _agenda,
    play: play,
    search: search,
    settings: _settings,
    programmes: (item) => unawaited(
      showPhoneProgrammes(context, _actions, item),
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final before = _phone;
    _phone = Phone.of(context);
    _wide = Phone.isWide(context);
    if (before == _phone || !_started) return;
    // Unfolded, or folded: the page that shows the same.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) open(layer);
    });
  }

  @override
  void initState() {
    super.initState();
    _asked = profiles.asks;
    _clock = Timer.periodic(
      const Duration(seconds: 15),
      (_) => setState(() {}),
    );
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!_leaving) viewing.wake();
      },
      onHide: Platform.isAndroid ? _onHide : null,
      onShow: Platform.isAndroid ? _onShow : null,
      onExitRequested: () async {
        await viewing.keepAll();
        await viewing.leaveAccount();
        return AppExitResponse.exit;
      },
    );
    viewing.place
      ..onConflict = _conflict
      ..onTaken = _taken;
    profiles.addListener(_followProfiles);
    library.addListener(_followLibrary);
    viewing.account.addListener(_followAccount);
    unawaited(_start());
  }

  void _onHide() {
    _hiddenAt = DateTime.now();
    viewing.leaveScreen();
  }

  void _onShow() {
    final since = _hiddenAt;
    final long =
        since != null && DateTime.now().difference(since) > _longAway;
    if (long) _offer.startAgain();
    if (long && profiles.asks) return _switch();
    viewing.comeBack();
  }

  /// Closes this profile, for Alpha to ask who watches.
  void _switch() => _leaveTo(widget.onLeft);

  void _leaveTo(VoidCallback next) {
    if (_leaving) return;
    _leaving = true;
    unawaited(viewing.close().whenComplete(() {
      if (mounted) next();
    }));
  }

  /// Signed out, here or from elsewhere, Alpha closes at once.
  void _followAccount() {
    switch (viewing.account.status) {
      case SyncStatus.signedOut || SyncStatus.expired:
        _leaveTo(widget.onLocked);
      case SyncStatus.ready when _isNew:
        setState(() => _isNew = false);
        // The account has several profiles, or a code.
        if (!_asked && profiles.asks) _leaveProfile();
      default:
    }
  }

  /// The code was typed, or this profile has none to leave.
  void _leaveProfile() {
    profiles.left();
    _switch();
  }

  /// Changed or removed, here or from the account.
  void _followProfiles() {
    if (!profiles.has(widget.profile.id)) return _switch();
    library.rule(picked: _profile.picked, guarded: _profile.asksToLeave);
  }

  /// The first source or groups may come from the pages of the account.
  void _followLibrary() {
    if (library.loading) return;
    final before = _hadNothing;
    _hadNothing = empty;
    if (before && !empty) _openIdle();
  }

  /// Never a black picture with nothing around.
  void _openIdle() {
    if (playback.status == PlaybackStatus.idle &&
        layer == StageLayer.none &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) open(StageLayer.home);
      });
    }
  }

  /// With a code to leave this profile, it comes first: the settings could
  /// take it away.
  Future<void> _unlocked(
    FutureOr<void> Function() run, {
    String reason = 'Pour changer les réglages de ce profil.',
  }) async {
    final allowed = !_profile.asksToLeave ||
        await askCode(
          context,
          profiles,
          _profile,
          widget.accountServer,
          reason: reason,
        );
    if (allowed && mounted) await run();
  }

  Future<void> _start() async {
    await viewing.start();
    if (_waiting) await viewing.received;
    if (!mounted || _leaving) return;
    if (_waiting) setState(() => _waiting = false);
    if (empty) {
      _started = true;
      return;
    }
    LibraryChannel? wanted() =>
        settings.on(Setting.resumeLast) ? library.lastChannel : null;
    // A key may have opened another page while the files were read.
    if (layer == StageLayer.none) open(StageLayer.home);
    final asked = await viewing.place.askAtStart(wanted, viewing.upToDate);
    _started = true;
    if (asked) return;
    _offer.look();
    final last = wanted();
    // Something else may have been chosen meanwhile.
    if (!mounted || last == null || playback.status != PlaybackStatus.idle) {
      return;
    }
    library.follow(last);
    viewing.resume(last);
  }

  /// Another device plays from the same source.
  void _conflict(Conflict conflict) {
    if (!mounted) return;
    unawaited(_orHome(showConflict(context, conflict, onAccept: _accepted)));
  }

  void _taken(String device, VoidCallback takeBack) {
    if (!mounted) return;
    unawaited(_orHome(showTaken(context, device, onBack: () {
      _accepted();
      takeBack();
    })));
  }

  bool _handingOver = false;

  void _accepted() {
    _handingOver = true;
    _close();
    showInfos();
  }

  /// Never a black picture: without an agreement, the home page.
  Future<void> _orHome(Future<void> panel) async {
    await panel;
    final accepted = _handingOver;
    _handingOver = false;
    if (!mounted || accepted || playback.status != PlaybackStatus.idle) return;
    if (layer == StageLayer.none) open(StageLayer.home);
    _offer.look();
  }

  @override
  void dispose() {
    for (final timer in [_clock, _infoTimer, _numberTimer]) {
      timer?.cancel();
    }
    _offer.dispose();
    profiles.removeListener(_followProfiles);
    library.removeListener(_followLibrary);
    viewing.account.removeListener(_followAccount);
    _lifecycle.dispose();
    viewing.dispose();
    _keys.dispose();
    super.dispose();
  }

  @override
  void open(StageLayer wanted) {
    if (empty) return;
    final next = _phone ? _onPhone(wanted) : wanted;
    // They would show what was not chosen for it.
    if (library.guarded && next == StageLayer.reminders) return;
    if (next != layer) _shift = 0;
    // On the picture, but after a title chosen in one of the lines.
    if (next == StageLayer.home && layer != StageLayer.catalogue) {
      _homePlace.row = null;
    }
    if (next != StageLayer.tv) viewing.keepPreview();
    setState(() => layer = next);
    if (_phone || next != StageLayer.search) {
      _shows(next) ? viewing.uncover() : viewing.cover();
    }
    // On a phone, only the search has a field to keep them.
    if (next == StageLayer.none || _phone && next != StageLayer.search) {
      _keys.requestFocus();
    }
    if (next == StageLayer.home) {
      // Once the page took the keys: the panel takes them after it.
      WidgetsBinding.instance.addPostFrameCallback((_) => _offer.look());
    }
  }

  bool _shows(StageLayer layer) =>
      _phone ? layer.showsPictureOnPhone : layer.showsPicture;

  /// A channel stays above the page it was chosen on; a film has its own.
  StageLayer _onPhone(StageLayer wanted) {
    switch (wanted) {
      case StageLayer.guide:
        _programmes = true;
        return StageLayer.tv;
      case StageLayer.none || StageLayer.band || StageLayer.channels:
        if (playback.feature != null) return StageLayer.none;
        return layer == StageLayer.home ? layer : StageLayer.tv;
      default:
        return wanted;
    }
  }

  /// The whole screen of a phone.
  bool get _full =>
      _phone &&
      _wide &&
      _shows(layer) &&
      playback.status != PlaybackStatus.idle;

  void _close() => open(StageLayer.none);

  /// Out of a page: the picture, or the home page when nothing plays.
  void _leavePage() => open(
        _phone || playback.status == PlaybackStatus.idle
            ? StageLayer.home
            : StageLayer.none,
      );

  /// The picture of the home page: the whole window, or the last channel when
  /// nothing plays.
  void _openPicture() {
    if (playback.status != PlaybackStatus.idle) {
      _close();
      showInfos();
    } else if (library.lastChannel case final last?) {
      play(last);
    }
  }

  void _openPage(MenuPage page) {
    switch (page) {
      case MenuPage.home:
        _homePlace.row = null;
        _titleFrom = null;
        open(StageLayer.home);
      case MenuPage.tv:
        _programmes = false;
        open(StageLayer.tv);
      case MenuPage.guide:
        open(StageLayer.guide);
      case MenuPage.films:
        _openCatalogue(TitleKind.film);
      case MenuPage.series:
        _openCatalogue(TitleKind.series);
      case MenuPage.mine:
        _forgetTitle();
        unawaited(_catalogue.openMine());
        open(StageLayer.catalogue);
      case MenuPage.history:
        open(StageLayer.history);
      case MenuPage.reminders:
        open(StageLayer.reminders);
    }
  }

  List<MenuEntry> _menu(MenuPage here) => mainMenu(
        here,
        videos: _catalogue.available,
        guarded: library.guarded,
        onPage: _openPage,
        onSearch: search,
        onSettings: _settings,
        onProfiles: profiles.areSeveral ? _change : null,
        onQuit: _quit,
        onUpdate: widget.updater?.waiting ?? false ? _update : null,
        onFullscreen: Platform.isAndroid ? null : toggleFullscreen,
      );

  @override
  void openBand(BandRow row) {
    if (empty) return;
    _bandRow = row;
    _bandTurn++;
    open(StageLayer.band);
  }

  @override
  void search() => open(StageLayer.search);

  @override
  void showInfos({bool mouse = false}) {
    _infoTimer?.cancel();
    _infoTimer = Timer(Duration(seconds: settings[Setting.bandSeconds]), () {
      if (mounted) {
        setState(() {
          _infos = false;
          _mouse = false;
        });
      }
    });
    if (!_infos || mouse != _mouse) {
      setState(() {
        _infos = true;
        _mouse = mouse;
      });
    }
  }

  void _hideInfos() {
    _infoTimer?.cancel();
    setState(() {
      _infos = false;
      _mouse = false;
    });
  }

  /// The bar shown before the band does not come back under it.
  void _closeBand() {
    _hideInfos();
    _close();
  }

  @override
  void play(LibraryChannel item, [Programme? replay]) {
    library.follow(item);
    viewing.watch(item, replay);
    // The film before may still be there, for a moment.
    _phone && layer != StageLayer.home ? open(StageLayer.tv) : _close();
    showInfos();
  }

  /// From the band: its own list goes on, not the one of the band.
  void _playPick(LibraryChannel item) {
    library.follow(item, leavesPicks: true);
    // Already there: only the picture is left to see.
    final watched =
        item.key == playback.current?.key && playback.replay == null;
    watched ? _close() : play(item);
  }

  /// From a page: what is already on the picture is not opened again.
  void _playHere(LibraryChannel item) {
    final watched =
        item.key == playback.current?.key && playback.replay == null;
    watched ? _openPicture() : play(item);
  }

  void _forgetTitle() {
    _title = null;
    _fromHistory = null;
    _titleFrom = null;
  }

  void _openCatalogue(TitleKind kind) {
    _forgetTitle();
    unawaited(_catalogue.open(kind));
    open(StageLayer.catalogue);
  }

  void _openTitle(VideoTitle title) {
    _title = title;
    // From the list of the person, back to it.
    if (!_catalogue.mine || !_catalogue.visible.contains(title)) {
      unawaited(_catalogue.open(title.kind));
    }
    open(StageLayer.catalogue);
  }

  void _closeTitle() {
    final from = _titleFrom;
    setState(_forgetTitle);
    if (from != null) open(from);
  }

  void _leaveVideo() {
    final title = viewing.leaveVideo();
    if (title != null) _openTitle(title);
  }

  /// Ends what plays, and shows what else there is.
  @override
  void stop() {
    if (playback.feature != null) return _leaveVideo();
    viewing.forgetAside();
    unawaited(playback.leave());
    open(StageLayer.home);
  }

  /// The programme or the episode [step] further.
  @override
  VoidCallback? beside(int step) => viewing.beside(step);

  void _clearRecents() => unawaited(showOptions(
        context,
        title: 'Effacer les chaînes récentes ?',
        changes: library,
        options: () => [
          Option(Icons.arrow_back_rounded, 'Garder', () {}),
          Option(Icons.delete_outline_rounded, 'Effacer', () {
            library.clearHistory();
            openBand(BandRow.channels);
          }),
        ],
      ));

  /// Back, from a key or the mouse.
  @override
  void back() {
    if (_phone) return _backOnPhone();
    if (layer != StageLayer.none) return _leavePage();
    // The bar goes first. Paused, it stays: there is nothing to hide.
    if (_infos && !playback.paused) return _hideInfos();
    _leavePicture();
  }

  void _leavePicture() =>
      playback.feature != null ? _leaveVideo() : open(StageLayer.home);

  void _backOnPhone() {
    if (_full) {
      unawaited(turn(lying: false));
    } else if (layer == StageLayer.catalogue && _title != null) {
      _closeTitle();
    } else if (layer == StageLayer.none && playback.feature != null) {
      _leaveVideo();
    } else if (layer == StageLayer.home) {
      unawaited(goToBackground());
    } else {
      open(StageLayer.home);
    }
  }

  @override
  void changeVolume(int step) {
    unawaited(playback.setVolume(playback.volume + step));
    library.rememberVolume(playback.volume);
    showInfos();
  }

  @override
  void zap(int step) {
    if (library.neighbour(playback.current, step) case final item?) play(item);
  }

  @override
  void watchReminder() {
    final item = library.byKey(reminder?.channelKey ?? '');
    setState(() => reminder = null);
    if (item != null) play(item);
  }

  void _change() => unawaited(
        _unlocked(_leaveProfile, reason: 'Pour quitter ce profil.'),
      );

  void _settings() => unawaited(_unlocked(() async {
        await showSettings(
          context,
          library,
          _catalogue,
          onAddSource: _addSource,
          account: viewing.account,
          onAccount: _account,
          profile: _profile.name,
          colour: () => colourName(_profile),
          onColour: () =>
              unawaited(showColours(context, profiles, widget.profile.id)),
          onProfiles: () => unawaited(showProfiles(
            context,
            viewing,
            server: widget.accountServer,
            onSwitch: _leaveProfile,
          )),
          updater: widget.updater,
          onUpdate: _update,
        );
        // The way of choosing the groups may have changed there.
        if (mounted && !_leaving) _openIdle();
      }));

  Future<void> _pick() => _unlocked(() async {
        await showPicked(context, library, _catalogue);
        if (mounted) open(StageLayer.home);
      });

  void _quit() => unawaited(quit(viewing));

  void _update({bool unasked = false}) => unawaited(showUpdateDialog(
        context,
        widget.updater!,
        unasked: unasked,
        onQuit: _quit,
      ));

  @override
  void type(int digit) {
    _numberTimer?.cancel();
    setState(() => _number = '$_number$digit');
    _numberTimer = Timer(_numberTime, () {
      final item = library.byNumber(int.parse(_number));
      setState(() => _number = '');
      if (item != null) play(item);
    });
  }

  Future<void> _addSource() =>
      _firstSources(() => showSourceDialog(context, library));

  Future<void> _account() => showAccountDialog(context, viewing.account);

  /// The home page opens by itself when the first sources come in.
  Future<void> _firstSources(Future<void> Function() ask) async {
    final first = library.sources.isEmpty;
    await ask();
    if (mounted && first && library.sources.isNotEmpty) {
      open(StageLayer.home);
    }
  }

  @override
  Future<void> toggleFullscreen() async {
    if (_phone) return turn(lying: !_wide);
    // Always so on Android.
    if (Platform.isAndroid) return;
    setState(() => _fullscreen = !_fullscreen);
    await (_fullscreen
        ? defaultEnterNativeFullscreen()
        : defaultExitNativeFullscreen());
  }

  void _onWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    changeVolume(event.scrollDelta.dy < 0 ? 5 : -5);
    showInfos(mouse: true);
  }

  /// The back button of the mouse, on every page.
  void _onPointer(PointerDownEvent event) {
    if (event.buttons != kBackMouseButton) return;
    layer == StageLayer.catalogue && _title != null
        ? _closeTitle()
        // Moving the mouse is what shows the bar: hiding it first would be
        // one click for nothing.
        : layer == StageLayer.none && !_phone
            ? _leavePicture()
            : back();
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        autofocus: true,
        onKeyEvent: onKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          // A keyboard on the screen covers the picture, it does not shrink it.
          resizeToAvoidBottomInset: false,
          body: ListenableBuilder(
            listenable: Listenable.merge(
              [
                library,
                playback,
                _agenda,
                _catalogue,
                widget.updater,
              ],
            ),
            // Going back leaves Alpha from the welcome page alone.
            builder: (context, _) => PopScope(
              canPop: empty,
              onPopInvokedWithResult: (gone, _) {
                if (!gone) back();
              },
              child: Listener(
                onPointerDown: _onPointer,
                child: _phone
                    ? _phoneStage(context)
                    : LayoutBuilder(builder: _stage),
              ),
            ),
          ),
        ),
      );

  Widget _stage(BuildContext context, BoxConstraints size) {
    final now = DateTime.now().toUtc();
    final guide = layer == StageLayer.guide;
    final home = layer == StageLayer.home;
    final tv = layer == StageLayer.tv;
    final small = guide || home || tv;
    // The programme has to be read beside it.
    final pictureWidth = home || tv
        ? ((size.maxHeight * 0.21).clamp(150.0, 300.0) * 16 / 9)
            .clamp(0.0, size.maxWidth * 0.42)
        : ((size.maxHeight * 0.34).clamp(180.0, 380.0) * 16 / 9)
            .clamp(0.0, size.maxWidth * 0.36);
    final pictureHeight = pictureWidth * 9 / 16;
    final empty = _bare;
    final resting = !_infos && layer == StageLayer.none;
    final idle = playback.status == PlaybackStatus.idle;
    // These pages show there what they would open.
    final nothing = (home || tv) && idle;
    return MouseRegion(
      cursor: resting ? SystemMouseCursors.none : MouseCursor.defer,
      onHover: (_) => showInfos(mouse: true),
      child: Stack(
        children: [
          if (guide)
            Positioned.fill(
              child: GuideLayer(
                actions: _actions,
                menu: _menu(MenuPage.guide),
                current: playback.current,
                replay: playback.replay,
                now: now,
                headerHeight: pictureHeight + guidePictureGap * 1.7,
                pictureWidth: pictureWidth,
                onShift: (shift) => setState(() => _shift = shift),
                onPreview: viewing.watch,
                onClose: _leavePage,
              ),
            ),
          if (home && !empty)
            Positioned.fill(
              child: HomeLayer(
                actions: _actions,
                catalogue: _catalogue,
                playback: playback,
                menu: _menu(MenuPage.home),
                place: _homePlace,
                now: now,
                headerHeight: pictureHeight + guidePictureGap * 1.4,
                picture: Size(pictureWidth, pictureHeight),
                onShift: (shift) => setState(() => _shift = shift),
                onPicture: _openPicture,
                onPlay: _playPick,
                onTitle: (title) {
                  _forgetTitle();
                  _titleFrom = StageLayer.home;
                  _openTitle(title);
                },
                onChannels: () => open(StageLayer.tv),
                onClose: _leavePage,
              ),
            ),
          if (tv)
            Positioned.fill(
              child: ChannelWall(
                actions: _actions,
                menu: _menu(MenuPage.tv),
                current: playback.current ?? viewing.aside,
                idle: idle && viewing.aside == null,
                picture: Size(pictureWidth, pictureHeight),
                now: now,
                onShift: (shift) => setState(() => _shift = shift),
                onPreview: viewing.preview,
                onPlay: _playHere,
                onClose: _leavePage,
              ),
            ),
          AnimatedPositioned(
            duration: slideTime,
            curve: slideCurve,
            top: small ? guidePictureGap : 0,
            left: tv
                ? ChannelWall.pictureLeft + _shift
                : small
                    ? MainMenu.narrowWidth + guidePictureGap + _shift
                    : 0,
            width: small ? pictureWidth : size.maxWidth,
            height: small ? pictureHeight : size.maxHeight,
            child: Visibility.maintain(
              visible: !nothing,
              child: Listener(
                onPointerSignal: _onWheel,
                child: Picture(
                  playback: playback,
                  small: small,
                  bare: layer == StageLayer.none,
                  onTap: () => layer == StageLayer.none
                      ? showInfos(mouse: true)
                      : home
                          ? _openPicture()
                          : _leavePage(),
                  onDoubleTap: toggleFullscreen,
                ),
              ),
            ),
          ),
          if (empty) Positioned.fill(child: _nothing()),
          if (!empty && !small)
            Positioned(left: 0, right: 0, bottom: 0, child: _band(now)),
          if (!empty && layer == StageLayer.none && _infos && _mouse)
            Positioned(
              top: 22,
              left: 22,
              child: BackArrow(
                label: playback.feature == null ? 'Accueil' : 'Retour',
                onTap: _leavePicture,
              ),
            ),
          _channels(now),
          if (layer == StageLayer.search)
            Positioned.fill(
              child: SearchLayer(
                actions: _actions,
                catalogue: _catalogue,
                over: !viewing.covered && !idle,
                onTitle: (title) {
                  _forgetTitle();
                  _openTitle(title);
                },
                onClose: _leavePage,
              ),
            ),
          if (layer == StageLayer.catalogue)
            Positioned.fill(
              child: CatalogueLayer(
                catalogue: _catalogue,
                title: _title,
                episodeKey: _fromHistory,
                menu: _menu(
                  _catalogue.mine
                      ? MenuPage.mine
                      : _catalogue.kind == TitleKind.film
                          ? MenuPage.films
                          : MenuPage.series,
                ),
                onTitle: (title) => title == null
                    ? _closeTitle()
                    : setState(() => _title = title),
                onPlay: viewing.watchVideo,
                onClose: _leavePage,
              ),
            ),
          if (layer == StageLayer.history)
            Positioned.fill(
              child: HistoryLayer(
                catalogue: _catalogue,
                menu: _menu(MenuPage.history),
                onOpen: (title, episodeKey) {
                  _fromHistory = episodeKey;
                  _titleFrom = StageLayer.history;
                  _openTitle(title);
                },
                onClose: _leavePage,
              ),
            ),
          if (layer == StageLayer.reminders)
            Positioned.fill(
              child: RemindersLayer(
                library: library,
                agenda: _agenda,
                menu: _menu(MenuPage.reminders),
                onClose: _leavePage,
              ),
            ),
          if (_number.isNotEmpty) _numberBox(),
          if (reminder case final plan?)
            Positioned(
              top: 32,
              left: 48,
              child: _banner(plan),
            ),
        ],
      ),
    );
  }

  /// Nothing left to see on the whole screen: as the phone is held.
  void _followFull() {
    if (_wasFull && !_full && _wide) unawaited(turn(lying: null));
    _wasFull = _full;
  }

  Widget _phoneStage(BuildContext context) {
    _followFull();
    final now = DateTime.now().toUtc();
    void openTitle(VideoTitle title) {
      final from = layer;
      _forgetTitle();
      if (from == StageLayer.home) _titleFrom = from;
      _openTitle(title);
    }

    return PhoneStage(
      pictured: _shows(layer) && playback.status != PlaybackStatus.idle,
      full: _full,
      typing: layer == StageLayer.search,
      picture: _phonePicture(context, now),
      page: PhonePages(
        layer: layer,
        viewing: viewing,
        actions: _actions,
        now: now,
        title: _title,
        episodeKey: _fromHistory,
        programmes: _programmes,
        onProgrammes: (shown) => setState(() => _programmes = shown),
        onPlay: layer == StageLayer.home ? _playPick : _playHere,
        onPicture: () {
          _programmes = true;
          open(playback.feature == null ? StageLayer.tv : StageLayer.none);
        },
        onChannels: () => _openPage(MenuPage.tv),
        onTitle: openTitle,
        onWatched: (title, episodeKey) {
          _fromHistory = episodeKey;
          _titleFrom = StageLayer.history;
          _openTitle(title);
        },
        onCloseTitle: _closeTitle,
        onClose: _leavePage,
      ),
      bar: PhoneBar(
        here: PhonePages.menuOf(layer, viewing),
        videos: _catalogue.available,
        guarded: library.guarded,
        onPage: _openPage,
        onSettings: _settings,
        onProfiles: profiles.areSeveral ? _change : null,
        onUpdate: widget.updater?.waiting ?? false ? _update : null,
      ),
      banner: reminder == null ? null : _banner(reminder!),
      welcome: _bare ? _nothing() : null,
    );
  }

  Widget _phonePicture(BuildContext context, DateTime now) {
    void options() => unawaited(showPictureOptions(
          context,
          title: playback.feature?.fullName ?? playback.current?.name ?? '',
          changes: Listenable.merge([library, playback]),
          actions: () => quickMenu(
            context,
            library: library,
            playback: playback,
            onSearch: search,
            onSettings: _settings,
          ),
        ));
    void fill(bool full) => unawaited(turn(lying: full));
    return PhonePicture(
      viewing: viewing,
      full: _full,
      onTap: () =>
          _infos ? setState(() => _infos = false) : showInfos(),
      onZap: zap,
      onFull: fill,
      onOptions: options,
      controls: PhoneControls(
        viewing: viewing,
        transport: Transport(
          viewing,
          onPrevious: beside(-1),
          onNext: beside(1),
          extras: const [],
        ),
        now: now,
        visible: _infos || playback.paused,
        full: _full,
        onTouched: showInfos,
        onFull: fill,
        onStop: stop,
        onOptions: options,
        onChannels: () => unawaited(showPhoneChannels(
          context,
          changes: Listenable.merge([library, playback]),
          actions: _actions,
          current: () => playback.current,
        )),
      ),
    );
  }

  Widget _banner(Plan plan) => ReminderBanner(
        plan: plan,
        channel: library.byKey(plan.channelKey)?.name ?? '',
        onWatch: watchReminder,
        onClose: () => setState(() => reminder = null),
      );

  Widget _nothing() => _waiting
      ? const AccountWait()
      : library.sources.isEmpty
          ? _welcome()
          : _toPick();

  Widget _welcome() => Welcome(
        text: _isNew
            ? 'Votre compte n’a pas encore pu être lu. Vérifiez la connexion : '
                'Alpha réessaie tout seul.'
            : 'Votre compte n’a pas encore de source. Ajoutez-la ici ou sur '
                '${widget.accountServer.authority}.',
        actions: [
          ('Ajouter une source', () => unawaited(_unlocked(_addSource))),
          ('Mon compte', () => unawaited(_unlocked(_account))),
          if (profiles.areSeveral) ('Changer de profil', _change),
        ],
      );

  Widget _toPick() => Welcome(
        key: const ValueKey('pick'),
        title: _profile.name,
        text: 'Ce profil ne montre que les groupes cochés, et aucun ne l’est. '
            'Cochez-les ici ou sur ${widget.accountServer.authority}.',
        actions: [
          ('Choisir les groupes', () => unawaited(_pick())),
          if (profiles.areSeveral) ('Changer de profil', _change),
        ],
      );

  Widget _band(DateTime now) {
    final active = layer == StageLayer.band;
    // Paused, the picture says so.
    final visible = active ||
        (layer == StageLayer.none && (_infos || playback.paused));
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: slideTime,
          child: BandLayer(
            key: ValueKey(active ? _bandTurn : null),
            viewing: viewing,
            transport: Transport(
              viewing,
              onPrevious: beside(-1),
              onNext: beside(1),
              // The arrows have these one step down; the mouse has no step.
              extras: [
                if (!active) ...[
                  (
                    icon: Icons.star_outline_rounded,
                    label: 'Favoris et chaînes récentes',
                    run: () => openBand(BandRow.channels),
                  ),
                  (
                    icon: Icons.tune_rounded,
                    label: 'Options',
                    run: () => openBand(BandRow.actions),
                  ),
                  (
                    icon: playback.muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    label: playback.muted
                        ? 'Remettre le son'
                        : 'Son, ${playback.volume.round()} %',
                    run: playback.toggleMute,
                  ),
                  if (!Platform.isAndroid) (
                    icon: _fullscreen
                        ? Icons.fullscreen_exit_rounded
                        : Icons.fullscreen_rounded,
                    label: _fullscreen
                        ? 'Quitter le plein écran'
                        : 'Plein écran',
                    run: toggleFullscreen,
                  ),
                ],
              ],
            ),
            now: now,
            row: active ? _bandRow : null,
            mouse: _mouse && _infos,
            actions: quickMenu(
              context,
              library: library,
              playback: playback,
              onSearch: search,
              onSettings: _settings,
            ),
            onPlay: _playPick,
            onClear: _clearRecents,
            onClose: _closeBand,
          ),
        ),
      ),
    );
  }

  Widget _channels(DateTime now) => Positioned(
        top: 0,
        bottom: 0,
        left: 0,
        right: 0,
        child: AnimatedSwitcher(
          duration: slideTime,
          switchInCurve: slideCurve,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => SlideTransition(
            position: Tween(begin: const Offset(-1, 0), end: Offset.zero)
                .animate(animation),
            child: child,
          ),
          child: layer != StageLayer.channels
              ? const SizedBox.shrink()
              : ChannelsLayer(
                  actions: _actions,
                  current: playback.current,
                  replay: playback.replay,
                  now: now,
                  onClose: _close,
                ),
        ),
      );

  Widget _numberBox() => Positioned(
        top: 40,
        left: 48,
        child: Text(
          _number,
          style: const TextStyle(
            fontSize: 84,
            fontWeight: FontWeight.w300,
            shadows: [Shadow(blurRadius: 18)],
          ),
        ),
      );
}

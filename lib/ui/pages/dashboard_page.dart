import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/fan_models.dart';
import '../../core/models/group_models.dart';
import '../../state/app_controller.dart';
import '../../state/fan_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/fan_card.dart';
import '../widgets/group_fan_card.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final PageController _pageController = PageController();
  int _page = 0;

  AppController get controller => widget.controller;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (index == _page) return;
    setState(() => _page = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(index,
          duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    final groups = controller.groups;
    final pageCount = 1 + groups.length;
    final page = _page < pageCount ? _page : pageCount - 1;
    if (page != _page) {
      _page = page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) _pageController.jumpToPage(page);
      });
    }
    return AnimatedBuilder(
      // 除控制器外还要听风扇本身：拖动只改 fan.canvasX/Y（不经过 AppController），
      // 画布高度必须跟着每次移动重算，否则内容高度会滞后跳变、滚动被夹回原位。
      animation: Listenable.merge([controller, ...controller.fans]),
      builder: (context, _) {
        return Column(
          children: [
            // 工具栏（含组胶囊与温度胶囊）固定在页面顶部：下方卡片滚动时不会跟着滚走。
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
              child: _buildToolbar(context, scheme, tokens, groups, page),
            ),
            Expanded(
              // 翻页由胶囊驱动；禁用横向手势，避免与卡片拖拽抢手势。
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) {
                  if (index != _page) setState(() => _page = index);
                },
                children: [
                  _FanBoard(
                    key: const ValueKey('board-all'),
                    controller: controller,
                    storageKey: 'dashboard_page',
                    fans: controller.fans,
                    groupLocks: {
                      for (final group in groups)
                        for (final id in group.memberIds) id: group.name,
                    },
                  ),
                  for (final group in groups)
                    _FanBoard(
                      key: ValueKey('board-${group.id}'),
                      controller: controller,
                      storageKey: 'dashboard_page_${group.id}',
                      fans: controller.groupMembers(group.id),
                      group: group,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildToolbar(
      BuildContext context, ColorScheme scheme, AppTokens tokens, List<FanGroup> groups, int page) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _PageCapsule(
                    label: '全部',
                    count: controller.fans.length,
                    selected: page == 0,
                    onTap: () => _goToPage(0),
                  ),
                  for (var i = 0; i < groups.length; i++)
                    _PageCapsule(
                      label: groups[i].name,
                      count: controller.groupMembers(groups[i].id).length,
                      selected: page == i + 1,
                      onTap: () => _goToPage(i + 1),
                    ),
                ],
              ),
            ),
          ),
          if (controller.showSensorPills)
            for (final pill in controller.sensorPills) _SensorPillChip(pill: pill),
          const SizedBox(width: 4),
          _buildMoreMenu(context, scheme, tokens),
        ],
      ),
    );
  }

  Widget _buildMoreMenu(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    final hasCandidates = controller.hasSensorCandidates;
    final itemStyle = MenuItemButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      textStyle: const TextStyle(fontFamily: kFanFontFamily, fontSize: 14, fontWeight: FontWeight.w600),
    );
    final labelStyle = TextStyle(
      fontFamily: kFanFontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );
    return MenuAnchor(
      // 菜单右缘对齐「更多」按钮，向左展开，避免贴到窗口右缘盖住滚动条。
      // （Windows 上 MenuAnchor 溢出时只会贴右边钳制，不会自动翻到左侧，需显式给负偏移。）
      style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
      alignmentOffset: const Offset(-206, 0),
      menuChildren: [
        MenuItemButton(
          style: itemStyle,
          leadingIcon: Icon(Icons.device_thermostat, size: 18, color: scheme.primary),
          onPressed: controller.openCalibrationPanel,
          child: Text('转速校准', style: labelStyle),
        ),
        MenuItemButton(
          style: itemStyle,
          leadingIcon: Icon(Icons.dashboard, size: 18, color: scheme.primary),
          trailingIcon: controller.freeLayoutEnabled ? Icon(Icons.check, size: 18, color: scheme.primary) : null,
          onPressed: () => controller.setFreeLayoutEnabled(!controller.freeLayoutEnabled),
          child: Text('自由摆放卡片', style: labelStyle),
        ),
        MenuItemButton(
          style: itemStyle,
          leadingIcon: Icon(Icons.bookmarks, size: 18, color: scheme.primary),
          onPressed: () => controller.saveProfile(),
          child: Text('保存当前档案', style: labelStyle),
        ),
        if (hasCandidates)
          SubmenuButton(
            style: itemStyle,
            leadingIcon: Icon(Icons.add, size: 18, color: scheme.primary),
            menuChildren: [
              for (final candidate in controller.sensorCandidates)
                MenuItemButton(
                  style: itemStyle,
                  leadingIcon: Icon(_iconForHardware(candidate.hardwareType), size: 17, color: scheme.primary),
                  onPressed: () => controller.addSensorPill(candidate),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(candidate.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: kFanFontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface)),
                      const SizedBox(height: 1),
                      Text(candidate.hardwareName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: kFanFontFamily,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
            ],
            child: Text('添加温度胶囊', style: labelStyle),
          )
        else
          MenuItemButton(
            style: itemStyle,
            leadingIcon: const Icon(Icons.add, size: 18),
            onPressed: null,
            child: Text(
              '添加温度胶囊',
              style: TextStyle(fontFamily: kFanFontFamily, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
      ],
      builder: (context, menuController, child) {
        return IconButton(
          tooltip: '更多',
          onPressed: () => menuController.isOpen ? menuController.close() : menuController.open(),
          icon: const Icon(Icons.more_vert, size: 20),
          color: scheme.onSurfaceVariant,
          style: IconButton.styleFrom(
            backgroundColor: tokens.subtleFill,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
        );
      },
    );
  }

  static IconData _iconForHardware(String type) {
    if (type == 'Cpu') return Icons.memory;
    if (type.startsWith('Gpu')) return Icons.developer_board;
    return Icons.thermostat;
  }
}

/// 一页控制台卡片面板：每页自带滚动视口与拖拽状态，页与页互不干扰。
class _FanBoard extends StatefulWidget {
  const _FanBoard({
    super.key,
    required this.controller,
    required this.storageKey,
    required this.fans,
    this.groupLocks = const {},
    this.group,
  });

  final AppController controller;
  final String storageKey;
  final List<FanController> fans;

  /// 风扇 id → 所属群组名。非空时该卡片加群组蒙版并禁止交互。
  final Map<String, String> groupLocks;

  /// 非空时本页为群组页：展示一张群组风扇卡片（成员列表 + 统一输出 + 接管）。
  final FanGroup? group;

  @override
  State<_FanBoard> createState() => _FanBoardState();
}

class _FanBoardState extends State<_FanBoard> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _scrollViewportKey = GlobalKey();

  AppController get controller => widget.controller;
  List<FanController> get fans => widget.fans;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        final canvasWidth = math.max(0.0, viewport.maxWidth - 48);
        final minCanvasHeight = math.max(320.0, viewport.maxHeight - 16);
        return KeyedSubtree(
          key: PageStorageKey(widget.storageKey),
          child: ListView(
            key: _scrollViewportKey,
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            children: [
              if (controller.calibrationPanelOpen) _CalibrationPanel(controller: controller),
              if (widget.group != null)
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: AppController.cardWidth,
                    child: GroupFanCard(controller: controller, group: widget.group!),
                  ),
                )
              else if (fans.isEmpty)
                _EmptyState(ready: controller.isReady)
              else if (controller.freeLayoutEnabled)
                _buildFreeLayout(Size(canvasWidth, _freeCanvasHeight(minCanvasHeight)))
              else
                _buildWrapLayout(context),
            ],
          ),
        );
      },
    );
  }

  /// 画布高度：至少铺满可视区域；卡片拖到更下方时画布随之增高，
  /// 支持继续向下拖拽（配合边缘自动滚动）。
  ///
  /// 画布高度不得低于「当前滚动位置 + 视口高度」（已扣除底部 16 留白）：
  /// 卡片上移时内容高度会收缩，若低于滚动位置会导致滚动被夹回、画面闪动且拖拽锚点失效。
  double _freeCanvasHeight(double minHeight) {
    var bottom = 0.0;
    for (final fan in fans) {
      bottom = math.max(bottom, fan.canvasY + estimatedCardHeight(fan));
    }
    var scrollFloor = 0.0;
    if (_scrollController.hasClients) {
      final position = _scrollController.position;
      scrollFloor = position.pixels + position.viewportDimension - 16;
    }
    return math.max(minHeight, math.max(bottom + 24, scrollFloor));
  }

  Widget _buildFreeLayout(Size bounds) {
    final ordered = [...fans]..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    final usable = Size(math.max(0, bounds.width), math.max(320, bounds.height));
    return SizedBox(
      height: usable.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final fan in ordered)
            _FreeDraggableCard(
              key: ValueKey(fan.id),
              fan: fan,
              controller: controller,
              bounds: usable,
              scrollController: _scrollController,
              scrollViewportKey: _scrollViewportKey,
              onDragStart: () => controller.bringFanToFront(fan),
              groupName: widget.groupLocks[fan.id],
            ),
        ],
      ),
    );
  }

  Widget _buildWrapLayout(BuildContext context) {
    return Wrap(
      spacing: AppController.cardGap,
      runSpacing: AppController.cardGap,
      crossAxisAlignment: WrapCrossAlignment.start,
      children: [
        for (final fan in fans)
          SizedBox(
            key: ValueKey(fan.id),
            width: AppController.cardWidth,
            child: FanCard(fan: fan, freeLayout: false, groupName: widget.groupLocks[fan.id]),
          ),
      ],
    );
  }

  static double estimatedCardHeight(FanController fan) {
    var height = 292.0;
    if (fan.isCurveMode) {
      height += 30;
      if (fan.isCurveExpanded) height += 174;
    }
    return height;
  }
}

/// 自由摆放卡片：以按下瞬间的全局指针坐标为锚点换算位置，横向钳制在画布内，
/// 纵向不再设「下墙」——拖到视口下方时画布随之增高，靠边缘自动滚动继续往下探。
/// 拖动期间通过透明 Overlay 锁定十字移动光标，避免离开把手或越过边界时闪烁。
class _FreeDraggableCard extends StatefulWidget {
  const _FreeDraggableCard({
    super.key,
    required this.fan,
    required this.controller,
    required this.bounds,
    required this.scrollController,
    required this.scrollViewportKey,
    required this.onDragStart,
    this.groupName,
  });

  final FanController fan;
  final AppController controller;
  final Size bounds;
  final ScrollController scrollController;
  final GlobalKey scrollViewportKey;
  final VoidCallback onDragStart;
  final String? groupName;

  @override
  State<_FreeDraggableCard> createState() => _FreeDraggableCardState();
}

class _FreeDraggableCardState extends State<_FreeDraggableCard> {
  /// 指针进入视口上下这个距离内开始自动滚动。
  static const double _edgeZone = 64;

  /// 单个计时周期内最多滚动的距离（越大越快）。
  static const double _edgeMaxStep = 18;

  final GlobalKey _cardKey = GlobalKey();
  Offset? _startGlobal;
  Offset? _startOrigin;
  Offset? _lastGlobal;
  double? _lastPixels;
  double _maxX = 0;
  OverlayEntry? _cursorLock;
  Timer? _autoScrollTimer;

  double _currentMaxX() => math.max(0, widget.bounds.width - AppController.cardWidth);

  void _onDragStart(Offset globalPosition) {
    _startGlobal = globalPosition;
    _lastGlobal = globalPosition;
    _startOrigin = Offset(widget.fan.canvasX, widget.fan.canvasY);
    _maxX = _currentMaxX();
    _lastPixels = widget.scrollController.hasClients ? widget.scrollController.position.pixels : null;
    widget.onDragStart();
    _installCursorLock();
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) => _autoScrollTick());
  }

  void _onDragMove(Offset globalPosition) {
    _lastGlobal = globalPosition;
    _syncScrollDrift();
    _applyDrag(globalPosition);
  }

  /// 将滚动位置的实际变化补偿进拖拽锚点：内容尺寸收缩或滚动被夹回时
  /// position.pixels 会自行变化，不补偿会导致卡片相对光标跳动。
  bool _syncScrollDrift() {
    if (!widget.scrollController.hasClients) return false;
    final pixels = widget.scrollController.position.pixels;
    final last = _lastPixels;
    _lastPixels = pixels;
    final origin = _startOrigin;
    if (last == null || origin == null) return false;
    final drift = pixels - last;
    if (drift == 0) return false;
    _startOrigin = origin + Offset(0, drift);
    return true;
  }

  void _applyDrag(Offset globalPosition) {
    final start = _startGlobal;
    final origin = _startOrigin;
    if (start == null || origin == null) return;
    final scale = widget.controller.uiScale;
    final x = (origin.dx + (globalPosition.dx - start.dx) / scale).clamp(0.0, _maxX);
    final y = math.max(0.0, origin.dy + (globalPosition.dy - start.dy) / scale);
    widget.controller.moveFan(widget.fan, x, y);
  }

  /// 指针贴近滚动视口上下边缘时自动滚动，并按滚动量补偿锚点，
  /// 使卡片始终跟随光标移动。
  void _autoScrollTick() {
    final pointer = _lastGlobal;
    if (pointer == null || _startOrigin == null) return;
    var moved = _syncScrollDrift();
    final step = _edgeScrollStep(pointer);
    if (step != 0 && widget.scrollController.hasClients) {
      final position = widget.scrollController.position;
      final target = (position.pixels + step).clamp(position.minScrollExtent, position.maxScrollExtent);
      if (target != position.pixels) {
        position.jumpTo(target);
        _syncScrollDrift();
        moved = true;
      }
    }
    if (moved) _applyDrag(pointer);
  }

  double _edgeScrollStep(Offset globalPosition) {
    final box = widget.scrollViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    final local = box.globalToLocal(globalPosition);
    final height = box.size.height;
    if (local.dy < _edgeZone) {
      final strength = ((_edgeZone - local.dy) / _edgeZone).clamp(0.0, 1.0);
      return -_edgeMaxStep * strength;
    }
    if (local.dy > height - _edgeZone) {
      final strength = ((local.dy - (height - _edgeZone)) / _edgeZone).clamp(0.0, 1.0);
      return _edgeMaxStep * strength;
    }
    return 0;
  }

  void _onDragEnd() {
    _startGlobal = null;
    _startOrigin = null;
    _lastGlobal = null;
    _lastPixels = null;
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _removeCursorLock();
    widget.controller.commitLayout();
  }

  void _installCursorLock() {
    _removeCursorLock();
    _cursorLock = OverlayEntry(
      builder: (_) => MouseRegion(
        cursor: SystemMouseCursors.move,
        hitTestBehavior: HitTestBehavior.translucent,
        child: const SizedBox.expand(),
      ),
    );
    Overlay.of(context).insert(_cursorLock!);
  }

  void _removeCursorLock() {
    _cursorLock?.remove();
    _cursorLock = null;
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _removeCursorLock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.fan,
      builder: (context, _) {
        return Positioned(
          left: widget.fan.canvasX.clamp(0.0, _currentMaxX()),
          top: math.max(0.0, widget.fan.canvasY),
          width: AppController.cardWidth,
          child: KeyedSubtree(
            key: _cardKey,
            child: FanCard(
              fan: widget.fan,
              freeLayout: true,
              groupName: widget.groupName,
              onDragStart: _onDragStart,
              onDragMove: _onDragMove,
              onDragEnd: _onDragEnd,
            ),
          ),
        );
      },
    );
  }
}

/// 页签胶囊：「全部」与各群组共用，点击切换到对应卡片页。
class _PageCapsule extends StatelessWidget {
  const _PageCapsule({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.0)),
            const SizedBox(width: 6),
            Badge(
              backgroundColor: tokens.subtleFill,
              textColor: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
              label: Text('$count',
                  style: TextStyle(
                      fontFamily: kFanFontFamily,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                      color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SensorPillChip extends StatelessWidget {
  const _SensorPillChip({required this.pill});

  final SensorPill pill;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Chip(
        avatar: Icon(_iconFor(pill.hardwareType), size: 15, color: scheme.primary),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(pill.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(width: 6),
            Text(pill.valueText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
        labelStyle: TextStyle(fontFamily: kFanFontFamily, color: scheme.onSurfaceVariant),
        backgroundColor: tokens.inputWellBackground,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        labelPadding: const EdgeInsets.only(left: 2, right: 6),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  static IconData _iconFor(String type) {
    if (type == 'Cpu') return Icons.memory;
    if (type.startsWith('Gpu')) return Icons.developer_board;
    return Icons.thermostat;
  }
}

class _CalibrationPanel extends StatelessWidget {
  const _CalibrationPanel({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration:
                        BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(9)),
                    alignment: Alignment.center,
                    child: Icon(Icons.device_thermostat, size: 17, color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('转速校准',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                        const SizedBox(height: 1),
                        Text('每批同时加速保持 5 秒取最高转速，再同时降到最低保持 5 秒取最低转速，结束后自动释放回系统自动管理。',
                            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: controller.canStartCalibration ? controller.calibrateAll : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('全部校准'),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    // 仅在校准进行中可点：点完释放当前批次回系统/BIOS，界面复位回未校准。
                    onPressed: controller.isCalibratingActive ? controller.abortCalibration : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('中止'),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: controller.canStartCalibration ? controller.closeCalibrationPanel : null,
                    icon: const Icon(Icons.close, size: 16),
                    color: scheme.onSurfaceVariant,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                    style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('同时校准',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 148,
                    child: Slider(
                      value: controller.calibrationConcurrency.toDouble(),
                      min: 1,
                      max: 8,
                      divisions: 7,
                      onChanged: (value) => controller.setCalibrationConcurrency(value.round()),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Chip(
                    label: Text('${controller.calibrationConcurrency} 路'),
                    labelStyle: TextStyle(
                        fontFamily: kFanFontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSecondaryContainer),
                    backgroundColor: scheme.secondaryContainer,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    padding: EdgeInsets.zero,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final row in controller.calibrationRows)
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: row.canStart ? () => controller.calibrateChannelById(row.id) : null,
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.secondaryContainer,
                    foregroundColor: scheme.onSecondaryContainer,
                    child: Icon(_iconForKind(row.kind), size: 18),
                  ),
                  title: Text(
                    row.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        row.channelLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 10.5, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
                      ),
                      if (row.isActive)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 1),
                          child: LinearProgressIndicator(
                            value: row.progress / 100,
                            minHeight: 4,
                            borderRadius: BorderRadius.circular(2),
                            backgroundColor: tokens.track,
                            color: scheme.primary,
                          ),
                        ),
                    ],
                  ),
                  trailing: Text(
                    row.statusText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: row.isActive || row.isDone ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconForKind(FanKind kind) => switch (kind) {
        FanKind.cpu => Icons.wind_power,
        FanKind.gpu => Icons.developer_board,
        FanKind.pump => Icons.water_drop,
        FanKind.vrm => Icons.memory,
        FanKind.system => Icons.air,
        FanKind.other => Icons.mode_fan_off,
      };
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.ready});

  final bool ready;

  @override
  Widget build(BuildContext context) {
    return EmptyStateCard(
      icon: ready ? Icons.mode_fan_off : Icons.hourglass_empty,
      title: ready ? '未发现可控制的风扇通道' : '正在读取硬件…',
      message: ready ? '请检查硬件访问权限或驱动安装状态。' : '首次读取硬件需要几秒钟。',
      minHeight: 280,
    );
  }
}

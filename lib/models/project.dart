import 'dart:convert';
import 'dart:math';

enum LayerKind { image, text, shape, sticker, particle, video }

enum TriggerKind {
  tap,
  doubleTap,
  longPress,
  swipeLeft,
  swipeRight,
  swipeUp,
  swipeDown,
  swipeHold,
  tiltLeft,
  tiltRight,
  tiltUp,
  tiltDown,
  shake,
  scroll,
  interval,
  unlock,
  morning,
  night,
  lowBattery,
  charging,
}

enum ActionKind {
  switchImage,
  fadeIn,
  fadeOut,
  zoomIn,
  zoomOut,
  pulse,
  move,
  parallax,
  rotate,
  shake,
  bounce,
  show,
  hide,
  flip,
  spin,
  wobble,
  glowPulse,
  particles,
  background,
  sound,
  vibrate,
  toggle,
}

enum TriggerArea { screen, layer, zone }

String label(Enum e) => e.name
    .replaceAllMapped(RegExp(r'[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}')
    .replaceFirstMapped(RegExp(r'^.'), (m) => m[0]!.toUpperCase());
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random.secure().nextInt(1 << 30).toRadixString(36)}';
double numValue(Map m, String k, double fallback) {
  final value = (m[k] as num?)?.toDouble();
  return value != null && value.isFinite ? value : fallback;
}

T enumValue<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

class WallLayer {
  String id, name, source, text, fit, blend, mask, particleStyle;
  LayerKind kind;
  bool visible, locked, transparent;
  double opacity,
      scale,
      rotation,
      x,
      y,
      width,
      height,
      blur,
      brightness,
      contrast,
      saturation,
      hue,
      grayscale,
      sepia,
      glow,
      vignette,
      depth;
  int color;
  WallLayer({
    String? id,
    this.name = 'Layer',
    this.kind = LayerKind.shape,
    this.source = '',
    this.text = 'LIVEWALL',
    this.fit = 'fill',
    this.blend = 'srcOver',
    this.mask = 'none',
    this.particleStyle = 'stars',
    this.visible = true,
    this.locked = false,
    this.transparent = true,
    this.opacity = 1,
    this.scale = 1,
    this.rotation = 0,
    this.x = .5,
    this.y = .5,
    this.width = .65,
    this.height = .5,
    this.blur = 0,
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.hue = 0,
    this.grayscale = 0,
    this.sepia = 0,
    this.glow = 0,
    this.vignette = 0,
    this.depth = 20,
    this.color = 0xffb7ff5a,
  }) : id = id ?? uid();
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'source': source,
    'text': text,
    'fit': fit,
    'blend': blend,
    'mask': mask,
    'particleStyle': particleStyle,
    'visible': visible,
    'locked': locked,
    'transparent': transparent,
    'opacity': opacity,
    'scale': scale,
    'rotation': rotation,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'blur': blur,
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'hue': hue,
    'grayscale': grayscale,
    'sepia': sepia,
    'glow': glow,
    'vignette': vignette,
    'depth': depth,
    'color': color,
  };
  factory WallLayer.fromJson(Map m) => WallLayer(
    id: m['id'] as String?,
    name: m['name'] as String? ?? 'Layer',
    kind: enumValue(LayerKind.values, m['kind'], LayerKind.shape),
    source: m['source'] as String? ?? '',
    text: m['text'] as String? ?? '',
    fit: m['fit'] as String? ?? 'fill',
    blend: m['blend'] as String? ?? 'srcOver',
    mask: m['mask'] as String? ?? 'none',
    particleStyle: m['particleStyle'] as String? ?? 'stars',
    visible: m['visible'] != false,
    locked: m['locked'] == true,
    transparent: m['transparent'] != false,
    opacity: numValue(m, 'opacity', 1).clamp(0, 1),
    scale: numValue(m, 'scale', 1).clamp(.05, 5),
    rotation: numValue(m, 'rotation', 0),
    x: numValue(m, 'x', .5),
    y: numValue(m, 'y', .5),
    width: numValue(m, 'width', .65).clamp(.02, 3),
    height: numValue(m, 'height', .5).clamp(.02, 3),
    blur: numValue(m, 'blur', 0).clamp(0, 30),
    brightness: numValue(m, 'brightness', 0).clamp(-1, 1),
    contrast: numValue(m, 'contrast', 1).clamp(0, 3),
    saturation: numValue(m, 'saturation', 1).clamp(0, 3),
    hue: numValue(m, 'hue', 0),
    grayscale: numValue(m, 'grayscale', 0).clamp(0, 1),
    sepia: numValue(m, 'sepia', 0).clamp(0, 1),
    glow: numValue(m, 'glow', 0).clamp(0, 30),
    vignette: numValue(m, 'vignette', 0).clamp(0, 1),
    depth: numValue(m, 'depth', 20),
    color: (m['color'] as num?)?.toInt() ?? 0xffb7ff5a,
  );
  WallLayer copy() => WallLayer.fromJson(toJson())..id = uid();
}

class WallAction {
  ActionKind kind;
  String target, other, value;
  double duration, amount, dx, dy;
  WallAction({
    this.kind = ActionKind.toggle,
    this.target = '',
    this.other = '',
    this.value = 'stars',
    this.duration = .3,
    this.amount = 1.2,
    this.dx = .1,
    this.dy = 0,
  });
  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'target': target,
    'other': other,
    'value': value,
    'duration': duration,
    'amount': amount,
    'dx': dx,
    'dy': dy,
  };
  factory WallAction.fromJson(Map m) => WallAction(
    kind: enumValue(ActionKind.values, m['kind'], ActionKind.toggle),
    target: m['target'] as String? ?? '',
    other: m['other'] as String? ?? '',
    value: m['value'] as String? ?? 'stars',
    duration: numValue(m, 'duration', .3).clamp(.1, 2),
    amount: numValue(m, 'amount', 1.2),
    dx: numValue(m, 'dx', .1),
    dy: numValue(m, 'dy', 0),
  );
}

class WallRule {
  String id, layer;
  TriggerKind trigger;
  TriggerArea area;
  bool enabled;
  double sensitivity, seconds, zoneX, zoneY, zoneW, zoneH;
  List<WallAction> actions;
  WallRule({
    String? id,
    this.layer = '',
    this.trigger = TriggerKind.tap,
    this.area = TriggerArea.screen,
    this.enabled = true,
    this.sensitivity = .5,
    this.seconds = 5,
    this.zoneX = .1,
    this.zoneY = .1,
    this.zoneW = .8,
    this.zoneH = .8,
    List<WallAction>? actions,
  }) : id = id ?? uid(),
       actions = actions ?? [];
  Map<String, dynamic> toJson() => {
    'id': id,
    'layer': layer,
    'trigger': trigger.name,
    'area': area.name,
    'enabled': enabled,
    'sensitivity': sensitivity,
    'seconds': seconds,
    'zoneX': zoneX,
    'zoneY': zoneY,
    'zoneW': zoneW,
    'zoneH': zoneH,
    'actions': actions.map((a) => a.toJson()).toList(),
  };
  factory WallRule.fromJson(Map m) => WallRule(
    id: m['id'] as String?,
    layer: m['layer'] as String? ?? '',
    trigger: enumValue(TriggerKind.values, m['trigger'], TriggerKind.tap),
    area: enumValue(TriggerArea.values, m['area'], TriggerArea.screen),
    enabled: m['enabled'] != false,
    sensitivity: numValue(m, 'sensitivity', .5).clamp(0, 1),
    seconds: numValue(m, 'seconds', 5).clamp(.2, 86400),
    zoneX: numValue(m, 'zoneX', .1).clamp(0, .95),
    zoneY: numValue(m, 'zoneY', .1).clamp(0, .95),
    zoneW: numValue(
      m,
      'zoneW',
      .8,
    ).clamp(.05, 1 - numValue(m, 'zoneX', .1).clamp(0, .95)),
    zoneH: numValue(
      m,
      'zoneH',
      .8,
    ).clamp(.05, 1 - numValue(m, 'zoneY', .1).clamp(0, .95)),
    actions: (m['actions'] as List? ?? [])
        .map((a) => WallAction.fromJson(a as Map))
        .toList(),
  );
}

class WallProject {
  String id, name;
  DateTime edited;
  int background, backgroundEnd;
  List<WallLayer> layers;
  List<WallRule> rules;
  WallProject({
    String? id,
    this.name = 'Untitled scene',
    DateTime? edited,
    this.background = 0xff101125,
    this.backgroundEnd = 0xff29183f,
    List<WallLayer>? layers,
    List<WallRule>? rules,
  }) : id = id ?? uid(),
       edited = edited ?? DateTime.now(),
       layers = layers ?? [],
       rules = rules ?? [];
  Map<String, dynamic> toJson() => {
    'version': 1,
    'id': id,
    'name': name,
    'edited': edited.toIso8601String(),
    'background': background,
    'backgroundEnd': backgroundEnd,
    'layers': layers.map((l) => l.toJson()).toList(),
    'rules': rules.map((r) => r.toJson()).toList(),
  };
  factory WallProject.fromJson(Map m) {
    if (m['version'] != 1 ||
        m['name'] is! String ||
        m['layers'] is! List ||
        m['rules'] is! List) {
      throw const FormatException('Unsupported or damaged .livewall project');
    }
    final p = WallProject(
      id: m['id'] as String?,
      name: m['name'] as String,
      edited: DateTime.tryParse(m['edited'] as String? ?? ''),
      background: (m['background'] as num?)?.toInt() ?? 0xff101125,
      backgroundEnd: (m['backgroundEnd'] as num?)?.toInt() ?? 0xff29183f,
      layers: (m['layers'] as List)
          .map((l) => WallLayer.fromJson(l as Map))
          .toList(),
      rules: (m['rules'] as List)
          .map((r) => WallRule.fromJson(r as Map))
          .toList(),
    );
    if (p.layers.map((l) => l.id).toSet().length != p.layers.length) {
      throw const FormatException('Duplicate layer identifiers');
    }
    return p;
  }
  WallProject snapshot() =>
      WallProject.fromJson(jsonDecode(jsonEncode(toJson())) as Map);
  WallProject duplicate() => snapshot()
    ..id = uid()
    ..name = '$name copy'
    ..edited = DateTime.now();
}

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../app/app_theme.dart';
import '../state/tracker_controller.dart';

/// Location preferences and optional city traffic sources.
Future<void> showTrafficSettingsSheet({
  required BuildContext context,
  required TrackerController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => _TrafficSettingsSheetBody(controller: controller),
  );
}

class _TrafficSettingsSheetBody extends StatefulWidget {
  final TrackerController controller;

  const _TrafficSettingsSheetBody({required this.controller});

  @override
  State<_TrafficSettingsSheetBody> createState() =>
      _TrafficSettingsSheetBodyState();
}

class _TrafficSettingsSheetBodyState extends State<_TrafficSettingsSheetBody> {
  late final TextEditingController _controller;
  late final _dock = TextEditingController(text: widget.controller.dockKey);
  bool _verifying = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.controller.tomTomApiKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    _dock.dispose();
    super.dispose();
  }

  Future<void> _verifyAndSave() async {
    final key = _controller.text.trim();
    if (key.isEmpty) {
      setState(() => _statusError = 'TomTom API key-ээ оруулна уу.');
      return;
    }
    setState(() {
      _verifying = true;
      _statusError = null;
    });

    try {
      // Test a single Ulaanbaatar traffic tile (z=12, x=3264, y=1425)
      final uri = Uri.parse(
        'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/12/3264/1425.png'
        '?key=${Uri.encodeQueryComponent(key)}&tileSize=256',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 7));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        await widget.controller.setTomTomApiKey(key, enableTraffic: true);
        if (mounted) Navigator.of(context).pop();
      } else if (resp.statusCode == 401 || resp.statusCode == 403) {
        setState(() {
          _verifying = false;
          _statusError =
              'API key буруу эсвэл Traffic API эрх идэвхгүй байна (${resp.statusCode}).';
        });
      } else {
        setState(() {
          _verifying = false;
          _statusError = 'TomTom сервер хариу алдаа: HTTP ${resp.statusCode}';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusError = 'Сүлжээний холболтоо шалгана уу.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([
                  widget.controller,
                  widget.controller.locationLayerSignal,
                ]),
                builder: (ctx, _) {
                  final ctrl = widget.controller;
                  final accuracy = ctrl.gpsAccuracy;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 14),
                      const Text(
                        'Тохиргоо',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Замын талд тааруулж чиглэл сонгох'),
                        subtitle: Text(
                          accuracy == null
                              ? 'GPS дохио алга'
                              : 'Байршлын нарийвчлал ±${accuracy.round()} м',
                        ),
                        value: ctrl.autoSide,
                        onChanged: ctrl.setAutoSide,
                      ),
                      const Text(
                        'Гараар сонгосон болон загвараас нээсэн чиглэл хэвээр үлдэнэ. Автоматаар дахин сонгуулах бол унтрааж асаана уу.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Замын ачаалал'),
                        subtitle: Text(
                          ctrl.dockKey.isNotEmpty
                              ? 'Dock · Улаанбаатар'
                              : ctrl.hasTrafficApiKey
                              ? 'TomTom'
                              : 'Автобусны тооцоолсон хурд',
                        ),
                        value: ctrl.trafficEnabled,
                        onChanged: (_) => ctrl.toggleTraffic(),
                      ),
                    ],
                  );
                },
              ),
              const Text(
                'Түлхүүргүй үед сонгосон чиглэлийн буудал хоорондын хурдыг автобусны мэдээллээс тооцно. Сүүлийн 8 минутын хэмжилттэй хэсгүүд өнгөөр ялгарна. Гэрлэн дохио болон зогсолт хурдад нөлөөлж болно.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 10),
              const Divider(),
              const Text(
                'Dock · Улаанбаатарын замын ачаалал',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'dock.mn-ээс авсан tiles:read эрхтэй нийтийн түлхүүр ашиглана. Зөвхөн хэмжилттэй замыг харуулна. Түлхүүр энэ төхөөрөмжид хадгалагдана.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              TextField(
                controller: _dock,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(hintText: 'Dock API түлхүүр'),
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                children: [
                  if (widget.controller.dockKey.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        widget.controller.setDockKey('');
                        Navigator.pop(context);
                      },
                      child: const Text('Түлхүүр устгах'),
                    ),
                  FilledButton(
                    onPressed: _dock.text.trim().isEmpty
                        ? null
                        : () {
                            widget.controller.setDockKey(_dock.text);
                            Navigator.pop(context);
                          },
                    child: const Text('Dock асаах'),
                  ),
                ],
              ),
              const Divider(),
              const Text(
                'TomTom-ийн жагсаалтад Монгол байхгүй тул Улаанбаатарт өгөгдөл харагдахгүй байж болно. Dock түлхүүртэй үед Dock ашиглана.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 12),
              const Text(
                'TomTom Traffic',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              // Color legend
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _LegendItem(color: Color(0xFF22C55E), label: 'Чөлөөтэй'),
                    _LegendItem(color: Color(0xFFEAB308), label: 'Удааширсан'),
                    _LegendItem(color: Color(0xFFEF4444), label: 'Түгжрэлтэй'),
                    _LegendItem(
                      color: Color(0xFF991B1B),
                      label: 'Хүнд түгжрэл',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'TomTom Traffic API ашиглах бол түлхүүр оруулна уу.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '1. developer.tomtom.com руу орж бүртгүүлнэ\n'
                '2. Dashboard → Keys → API Key-ээ хуулж доор оруулна',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _controller,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: 'TomTom API Key оруулах...',
                  hintStyle: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: AppTheme.bgDark,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _statusError = null);
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_statusError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusError!,
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontSize: 12,
                  ),
                ),
              ],
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  if (widget.controller.tomTomApiKey.isNotEmpty)
                    TextButton(
                      onPressed: _verifying
                          ? null
                          : () async {
                              await widget.controller.setTomTomApiKey(
                                '',
                                enableTraffic: false,
                              );
                              if (context.mounted) Navigator.of(context).pop();
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                      ),
                      child: const Text('Key устгах'),
                    ),
                  FilledButton.icon(
                    onPressed:
                        _verifying || widget.controller.dockKey.isNotEmpty
                        ? null
                        : _verifyAndSave,
                    icon: _verifying
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _verifying ? 'Шалгаж байна...' : 'Хадгалж асаах',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentDark,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.textPrimary),
        ),
      ],
    );
  }
}

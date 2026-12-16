import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../state/tracker_controller.dart';

class TemplateEditor extends StatefulWidget {
  const TemplateEditor({
    super.key,
    required this.controller,
    required this.original,
  });
  final TrackerController controller;
  final String original;

  @override
  State<TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<TemplateEditor> {
  late String name = widget.original;
  late final routes = widget.controller.templateDraft(widget.original);
  final search = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => saving = true);
    final ok = await widget.controller.updateTemplate(
      widget.original,
      name,
      routes,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Загварыг хадгалж чадсангүй.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final duplicate =
        name != widget.original && ctrl.templateNames.contains(name);
    final valid = name.isNotEmpty && !duplicate && routes.isNotEmpty;
    final query = search.text.trim();
    final results = query.isEmpty
        ? const <BusRoute>[]
        : ctrl.searchCatalog(query);
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(
          leading: CloseButton(
            onPressed: saving ? () {} : () => Navigator.pop(context),
          ),
          title: const Text('Загвар засах', style: TextStyle(fontSize: 17)),
          titleSpacing: 0,
          actions: [
            TextButton(
              onPressed: valid && !saving ? _save : null,
              child: const Text('Хадгалах'),
            ),
          ],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: saving,
            child: ListView(
              padding: const EdgeInsets.all(14),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                TextFormField(
                  initialValue: widget.original,
                  maxLength: 28,
                  decoration: InputDecoration(
                    labelText: 'Загварын нэр',
                    errorText: duplicate ? 'Энэ нэрээр хадгалсан байна' : null,
                  ),
                  onChanged: (value) => setState(() => name = value.trim()),
                ),
                TextField(
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Чиглэл хайж нэмэх',
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Хайлт арилгах',
                            onPressed: () => setState(search.clear),
                          ),
                  ),
                ),
                if (query.isNotEmpty) ...[
                  if (results.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Чиглэл олдсонгүй'),
                    ),
                  for (final route in results)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(route.name),
                      subtitle: Text(
                        '${route.startStation} ↔ ${route.endStation}',
                      ),
                      trailing: Icon(
                        routes.containsKey(route.routeId)
                            ? Icons.check
                            : Icons.add,
                      ),
                      enabled: !routes.containsKey(route.routeId),
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          routes[route.routeId] = RouteDirectionFilter.all;
                          search.clear();
                        });
                      },
                    ),
                ] else ...[
                  if (ctrl.activeRoutes.isNotEmpty)
                    TextButton.icon(
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Газрын зураг дээрх сонголтоор солих'),
                      onPressed: () => setState(() {
                        routes
                          ..clear()
                          ..addAll({
                            for (final e in ctrl.activeRoutes.entries)
                              e.key: e.value.filter,
                          });
                      }),
                    ),
                  if (routes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Дор хаяж нэг чиглэл нэмнэ үү.'),
                    ),
                  for (final id in routes.keys) _routeCard(id),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _routeCard(int id) {
    final route = widget.controller.catalogRoute(id);
    final label = route?.name ?? '#$id';
    final filter = routes[id]!;
    final directions = route == null
        ? null
        : widget.controller.catalogDirections(id);
    final text = directions == null
        ? 'Энэ чиглэл олдсонгүй'
        : switch (filter) {
            RouteDirectionFilter.all =>
              '${route!.startStation} ↔ ${route.endStation}',
            RouteDirectionFilter.outbound => directions.outbound.label,
            RouteDirectionFilter.returnDir => directions.returnDir.label,
          };
    return Card(
      key: ValueKey(id),
      color: AppTheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: AppTheme.accent,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '$label чиглэлийг хасах',
                  onPressed: () => setState(() => routes.remove(id)),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
            Text(text, style: const TextStyle(fontSize: 14)),
            if (directions != null)
              Wrap(
                spacing: 6,
                children: [
                  for (final side in RouteDirectionFilter.values)
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(switch (side) {
                        RouteDirectionFilter.all => 'Хоёул',
                        RouteDirectionFilter.outbound => 'Явах',
                        RouteDirectionFilter.returnDir => 'Буцах',
                      }),
                      selected: filter == side,
                      onSelected: (_) => setState(() => routes[id] = side),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

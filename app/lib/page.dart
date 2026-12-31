import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:material_ui/material_ui.dart';

import 'agent/agent.dart';
import 'agent/contract.dart';
import 'session.dart';
import 'surface/catalog.dart';

/// The app is a shell plus whatever the agent decides a screen is.
///
/// Hand-written: this bar, the error state, and the catalog registry. Everything
/// inside the surface below comes from the agent as A2UI messages.
class GenPage extends StatefulWidget {
  const GenPage({super.key, required this.session, required this.agent});

  final Session session;
  final GenAgent agent;

  @override
  State<GenPage> createState() => _GenPageState();
}

class _GenPageState extends State<GenPage> {
  static const _suggestions = [
    'How did the race unfold?',
    'Who had the best race pace?',
    'Was the undercut worth it?',
    'Show me the last 10 laps',
    'Show me the strategy',
    'What were the conditions?',
  ];

  late final MessageProcessor<ComponentImplementation> _processor;
  final _controller = TextEditingController();
  SurfaceModel<ComponentImplementation>? _surface;
  SurfacePlan? _plan;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _processor = MessageProcessor<ComponentImplementation>(
      catalogs: [basicCatalog(), raceCatalog(widget.session)],
    );
    _processor.model.onSurfaceCreated.subscribe((created) {
      if (!mounted) return;
      setState(() => _surface = created);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask(_suggestions.first));
  }

  @override
  void dispose() {
    _processor.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _ask(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final plan = await widget.agent.ask(trimmed, widget.session);
      if (!mounted) return;
      if (plan.isEmpty) {
        throw FormatException(
          'the agent returned nothing the catalog can render'
          '${plan.dropped.isEmpty ? '' : ' (${plan.dropped.take(2).join('; ')})'}',
        );
      }
      // The plan carries ready-made A2UI messages with a freshly minted surface
      // id, so the page no longer builds or versions them.
      _processor.processMessages(plan.messages);
      setState(() {
        _plan = plan;
        _busy = false;
        // Clear the box: leaving the previous question in it invites the next
        // one to be typed on top of it.
        if (_controller.text.trim() == trimmed) _controller.clear();
      });
    } catch (e) {
      if (!mounted) return;
      // Keep the previous surface: a stale screen beats a blank one.
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
              children: [
                _topBar(context, scheme),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _ask,
                        decoration: const InputDecoration(
                          hintText: 'Ask the agent for a screen…',
                          prefixIcon: Icon(Icons.auto_awesome, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _busy ? null : () => _ask(_controller.text),
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.arrow_forward, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(right: 24),
                    itemCount: _suggestions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => ActionChip(
                      label: Text(_suggestions[i]),
                      onPressed: _busy
                          ? null
                          : () {
                              _controller.text = _suggestions[i];
                              _ask(_suggestions[i]);
                            },
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  _errorBox(context, scheme),
                ],
                const SizedBox(height: 18),
                if (_surface == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  A2uiSurface(
                    key: ObjectKey(_surface),
                    surface: _surface!,
                    fallbacks: A2uiFallbacks(
                      pending: (context, info) =>
                          info.parentComponentType == null ? const SizedBox(height: 24) : null,
                    ),
                  ),
                const SizedBox(height: 18),
                _footer(context, scheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, ColorScheme scheme) => Row(
    children: [
      Container(
        width: 4,
        height: 30,
        decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 10),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'GENUI MOBILE',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.6),
          ),
          Text(
            '${widget.session.meta.race} · ${widget.session.meta.date}',
            style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.5)),
          ),
        ],
      ),
      const Spacer(),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Icon(Icons.memory, size: 11, color: scheme.primary),
            const SizedBox(width: 5),
            Text(
              widget.agent.name,
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _errorBox(BuildContext context, ColorScheme scheme) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: scheme.errorContainer.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.warning_amber_rounded, size: 16, color: scheme.error),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'That screen did not arrive. Showing the last one.\n$_error',
            style: TextStyle(fontSize: 11, height: 1.5, color: scheme.onSurface.withValues(alpha: 0.8)),
          ),
        ),
      ],
    ),
  );

  Widget _footer(BuildContext context, ColorScheme scheme) {
    final answer = _plan;
    if (answer == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.bolt_outlined, size: 12, color: scheme.onSurface.withValues(alpha: 0.3)),
            const SizedBox(width: 6),
            Text(
              answer.source,
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.6,
                color: scheme.onSurface.withValues(alpha: 0.32),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          answer.trace.join('  ·  '),
          style: TextStyle(
            fontSize: 10,
            height: 1.5,
            fontFamily: 'monospace',
            color: scheme.onSurface.withValues(alpha: 0.26),
          ),
        ),
      ],
    );
  }
}

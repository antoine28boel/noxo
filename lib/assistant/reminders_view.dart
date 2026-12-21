import 'package:flutter/material.dart';

import 'panel_style.dart';

/// Settings: the phone that also receives Noxo's reminders, through a
/// notification service of Home Assistant (optional).
class PhoneNotifyForm extends StatefulWidget {
  const PhoneNotifyForm({
    super.key,
    required this.loadServices,
    required this.service,
    required this.onSave,
  });

  final Future<List<String>> Function() loadServices;
  final String service;
  final void Function(String service) onSave;

  @override
  State<PhoneNotifyForm> createState() => _PhoneNotifyFormState();
}

class _PhoneNotifyFormState extends State<PhoneNotifyForm> {
  late String _service = widget.service;
  List<String>? _services;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final services = await widget.loadServices();
      if (mounted) setState(() => _services = services);
    } catch (_) {
      if (mounted) setState(() => _error = 'Home Assistant injoignable.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    return PanelSection(
      title: 'Rappels sur le téléphone',
      children: [
        const PanelNote(
          'Les tâches et leurs rappels restent dans Noxo. Si tu veux, Home '
          'Assistant envoie aussi chaque rappel sur ton téléphone (app Compagnon).',
        ),
        const SizedBox(height: 8),
        if (_error != null)
          PanelNote(_error!, error: true)
        else if (services == null)
          const PanelNote('Chargement…')
        else
          DropdownButton<String>(
            value: _service,
            isExpanded: true,
            dropdownColor: panelCard,
            items: [
              const DropdownMenuItem(value: '', child: Text('Téléphone : pas de notification')),
              for (final s in services) DropdownMenuItem(value: s, child: Text(s)),
              if (_service.isNotEmpty && !services.contains(_service))
                DropdownMenuItem(value: _service, child: Text('$_service (introuvable)')),
            ],
            onChanged: (value) {
              setState(() => _service = value ?? '');
              widget.onSave(_service);
            },
          ),
      ],
    );
  }
}

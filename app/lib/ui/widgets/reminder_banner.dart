import 'package:material_ui/material_ui.dart';

import '../../core/agenda.dart';
import '../phone/phone.dart';
import '../alpha_theme.dart';
import '../messages.dart';

class ReminderBanner extends StatelessWidget {
  const ReminderBanner({
    super.key,
    required this.plan,
    required this.channel,
    required this.onWatch,
    required this.onClose,
  });

  final Plan plan;
  final String channel;
  final VoidCallback onWatch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final phone = Phone.of(context);
    final words = _words();
    return Material(
        color: Tone.raised,
        elevation: 12,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: phone
              ? const EdgeInsets.fromLTRB(16, 12, 4, 12)
              : const EdgeInsets.all(20),
          child: Row(
            mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: Tone.accent,
                size: 30,
              ),
              SizedBox(width: phone ? 12 : 16),
              if (phone)
                Expanded(child: words)
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: words,
                ),
              SizedBox(width: phone ? 10 : 20),
              FilledButton(
                onPressed: onWatch,
                child: Text(phone ? 'Regarder' : 'Regarder (O)'),
              ),
              IconButton(
                tooltip: 'Ignorer',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      );
  }

  Widget _words() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            plan.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          Text(
            '${clock(plan.start)}, sur $channel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, color: Tone.soft),
          ),
        ],
      );
}

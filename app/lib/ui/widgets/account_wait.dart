import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'alpha_loader.dart';

/// The account comes to this device for the first time.
class AccountWait extends StatelessWidget {
  const AccountWait({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Tone.ground,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AlphaLoader(),
            SizedBox(height: 40),
            Text(
              'Synchronisation de votre compte…',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, color: Tone.soft),
            ),
          ],
        ),
      );
}

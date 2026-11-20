import 'package:flutter/material.dart';
import '../models/user_profile.dart';
import '../services/theme_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onResetOnboarding;

  const ProfileScreen({super.key, this.onResetOnboarding});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserProfile? _profile;
  bool _isDarkMode = ThemeService().isDarkMode;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  void _loadProfile() {
    setState(() {
      _profile = UserService().getProfile();
    });
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Demo & Replay AI Onboarding?'),
        content: const Text(
          'This will clear your saved profile and return to the starting AI questionnaire for demonstration.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset Demo'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await UserService().resetOnboarding();
      if (!mounted) return;
      Navigator.of(context).pop(); // Close profile screen
      widget.onResetOnboarding?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final name = profile?.name.isNotEmpty == true ? profile!.name : 'Traveler';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'T';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Traveler Profile'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // User Header Card
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: Colors.teal.shade700,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 36,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.badgeBackground(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.badgeBorder(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified,
                          size: 14,
                          color: AppTheme.badgeText(context),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Verified LocalLens Explorer',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.badgeText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // AI Persona Summary
            if (profile != null && profile.summary.isNotEmpty) ...[
              const Text(
                'Traveler Persona',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.highlightContainer(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.badgeBorder(context)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      color: AppTheme.badgeText(context),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        profile.summary,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: AppTheme.highlightText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Personalized AI Tags
            const Text(
              'Your Travel Tags',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (profile != null && profile.tags.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: profile.tags.map((tag) {
                  return Chip(
                    avatar: const Icon(Icons.tag, size: 16),
                    label: Text(tag),
                    backgroundColor: AppTheme.badgeBackground(context),
                    labelStyle: TextStyle(
                      color: AppTheme.badgeText(context),
                      fontWeight: FontWeight.w600,
                    ),
                  );
                }).toList(),
              )
            else
              const Text(
                'Complete the AI onboarding to generate your personalized tags.',
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
            const SizedBox(height: 24),

            // Saved Preferences & Settings
            const Text(
              'Saved Preferences',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      title: const Text(
                        'Dark Theme',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        _isDarkMode ? 'Dark mode enabled' : 'Light mode enabled',
                        style: const TextStyle(fontSize: 12),
                      ),
                      secondary: Icon(
                        _isDarkMode ? Icons.dark_mode : Icons.light_mode,
                        color: Colors.teal,
                      ),
                      value: _isDarkMode,
                      onChanged: (val) {
                        setState(() => _isDarkMode = val);
                        ThemeService().setDarkMode(val);
                      },
                    ),
                    if (profile != null && profile.preferences.isNotEmpty) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.psychology,
                                  size: 18,
                                  color: Colors.teal.shade700,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Travel Style Notes',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              profile.preferences,
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.color
                                    ?.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Development / Judge Presentation Demo Reset Button
            const Divider(),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade700,
                side: BorderSide(color: Colors.red.shade300),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: _confirmReset,
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset App & Replay AI Questionnaire'),
            ),
            const SizedBox(height: 8),
            Text(
              'Demo Tool: Resets onboarding so judges can experience the 5-question AI interview from scratch.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

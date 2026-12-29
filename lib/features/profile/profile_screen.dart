import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/api_error.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/auth/auth.dart';
import 'package:nexus_mobile/core/media/cloudinary.dart';
import 'package:nexus_mobile/core/media/pick_image.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/profile/sessions_screen.dart';

/// Shared profile header + inline Details / Sessions tab swap (no route jump).
class ProfileFrame extends ConsumerWidget {
  const new({
    required this.tab,
    required this.children,
    this.onTabChanged,
    this.onRefresh,
    super.key,
  });

  final String tab;
  final List<Widget> children;
  final ValueChanged<String>? onTabChanged;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.nx;
    final user = ref.watch(currentUserProvider);
    final parts = (user?.name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final title = parts.length < 2 ? (parts.firstOrNull ?? 'Your') : parts.sublist(0, parts.length - 1).join(' ');
    final accent = parts.length < 2 ? (parts.isEmpty ? 'profile' : null) : parts.last;
    final since = user?.createdAt;

    return NxPage(
      onRefresh: onRefresh,
      children: [
        NxStage(
          eyebrow: since == null ? 'Profile' : 'Profile · member since ${DateFormat('MMMM y').format(since)}',
          title: title,
          accent: accent,
          lede: user?.email,
          visual: user?.media != null
              ? NxImage(media: user!.media, variant: MediaVariant.avatar, avatar: true, semanticLabel: user.name)
              : Container(
                  color: c.acc.withValues(alpha: .22),
                  alignment: Alignment.center,
                  child: Text(user?.initials ?? '?', style: NxText.display(size: 56, color: c.acc)),
                ),
          actions: [
            NxButton(
              user?.media != null ? 'Change photo' : 'Add a photo',
              icon: LucideIcons.image,
              variant: NxButtonVariant.secondary,
              onPressed: user == null
                  ? null
                  : () async {
                      final image = await pickAndUploadImage(
                        context,
                        ref,
                        collection: 'avatar',
                        attachType: 'user',
                        attachId: user.id,
                        role: 'avatar',
                        title: 'Profile photo',
                      );
                      if (image != null) {
                        ref.read(authProvider.notifier).updateUser(user.copyWith(media: image));
                      }
                    },
            ),
          ],
        ),
        const SizedBox(height: 24),
        NxPillNav<String>(
          items: const [('details', 'Details'), ('sessions', 'Sessions')],
          value: tab,
          onChanged: onTabChanged ?? (_) {},
        ),
        const SizedBox(height: 20),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(anim),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey(tab),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class ProfileScreen extends ConsumerStatefulWidget {
  const new({this.initialTab = 'details', super.key});

  final String initialTab;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late String _tab = widget.initialTab;
  late final _name = TextEditingController(text: ref.read(currentUserProvider)?.name ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final json = asJson(await ref.read(apiClientProvider).patch('/auth/profile', data: {'name': name}));
      ref.read(authProvider.notifier).updateUser(User.fromJson(json));
      if (mounted) showNxToast(context, 'Profile saved');
    } on Object catch (e) {
      setState(() => _error = ApiError.from(e).field('name') ?? ApiError.from(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final user = ref.watch(currentUserProvider);
    final isSessions = _tab == 'sessions';

    return ProfileFrame(
      tab: _tab,
      onTabChanged: (v) => setState(() => _tab = v),
      onRefresh: () => isSessions
          ? ref.refresh(sessionsProvider.future)
          : ref.read(authProvider.notifier).reloadUser(),
      children: isSessions
          ? const [SessionsContent()]
          : [
              NxTextField(
                label: 'Name',
                controller: _name,
                error: _error,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 18),
              // Clean open hairline rows (zero card-in-card, no wrapping email!)
              _MetaRow(icon: LucideIcons.mail, label: 'Email', value: user?.email ?? '—', c: c),
              _MetaRow(
                icon: LucideIcons.calendar,
                label: 'Member since',
                value: user?.createdAt == null ? '—' : DateFormat('d MMM y').format(user!.createdAt!),
                c: c,
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: NxButton('Save', loading: _saving, onPressed: _save),
              ),
            ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const new({required this.icon, required this.label, required this.value, required this.c});

  final IconData icon;
  final String label;
  final String value;
  final NexusColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
      child: Row(
        children: [
          Icon(icon, size: 16, color: c.ink3),
          const SizedBox(width: 10),
          Text(label, style: NxText.sans(size: 13, color: c.ink3)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: NxText.sans(size: 14, weight: FontWeight.w600, color: c.ink),
            ),
          ),
        ],
      ),
    );
  }
}

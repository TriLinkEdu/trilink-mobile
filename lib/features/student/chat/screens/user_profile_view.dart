import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/di/injection_container.dart';
import '../repositories/student_chat_repository.dart';

class UserProfileView extends StatefulWidget {
  final String userId;
  final String userName;
  final String? userRole;
  final String? userGrade;
  final String? profileImage;

  const UserProfileView({
    super.key,
    required this.userId,
    required this.userName,
    this.userRole,
    this.userGrade,
    this.profileImage,
  });

  @override
  State<UserProfileView> createState() => _UserProfileViewState();
}

class _UserProfileViewState extends State<UserProfileView> {
  final _repository = sl<StudentChatRepository>();

  bool _loading = true;
  int _totalXp = 0;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    try {
      final profile = await _repository.fetchInteractionProfile(widget.userId);

      setState(() {
        _totalXp = profile.totalXp;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(title: const Text('Profile'), elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 24),
                  // Profile Picture
                  _buildProfilePicture(theme),
                  const SizedBox(height: 16),
                  // Name
                  Text(
                    widget.userName,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Role Badge
                  if (widget.userRole != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getRoleColor(theme),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        widget.userRole!.toUpperCase(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  // Info Cards
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        if (widget.userGrade != null)
                          _buildInfoCard(
                            theme,
                            icon: Icons.school,
                            label: 'Grade',
                            value: widget.userGrade!,
                          ),
                        if (widget.userRole == 'student')
                          _buildInfoCard(
                            theme,
                            icon: Icons.stars,
                            label: 'Total XP',
                            value: '$_totalXp XP',
                          ),
                        const SizedBox(height: 24),
                        // Action Buttons
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildProfilePicture(ThemeData theme) {
    if (widget.profileImage != null && widget.profileImage!.isNotEmpty) {
      final imageUrl = widget.profileImage!.startsWith('http')
          ? widget.profileImage!
          : '${ApiConstants.baseUrl}${widget.profileImage}';

      return CircleAvatar(
        radius: 60,
        backgroundImage: NetworkImage(imageUrl),
        onBackgroundImageError: (_, __) {},
      );
    }

    // Generate avatar from initials
    final initials = _getInitials(widget.userName);
    final color = _getColorFromString(widget.userId);

    return CircleAvatar(
      radius: 60,
      backgroundColor: color,
      child: Text(
        initials,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 32,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildInfoCard(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
  }

  Color _getColorFromString(String str) {
    final colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.pink,
      Colors.indigo,
      Colors.cyan,
    ];
    final hash = str.hashCode.abs();
    return colors[hash % colors.length];
  }

  Color _getRoleColor(ThemeData theme) {
    if (widget.userRole == 'teacher') return Colors.orange;
    if (widget.userRole == 'student') return theme.colorScheme.primary;
    return Colors.grey;
  }
}

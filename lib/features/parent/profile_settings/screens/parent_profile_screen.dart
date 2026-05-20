import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/validation/validators.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../features/auth/services/auth_service.dart';
import '../../../../core/routes/route_names.dart';
import '../../../shared/widgets/role_page_background.dart';
import '../../student_info/screens/parent_student_info_screen.dart';

class ParentProfileScreen extends StatefulWidget {
  final bool isTabView;

  const ParentProfileScreen({super.key, this.isTabView = false});

  @override
  State<ParentProfileScreen> createState() => _ParentProfileScreenState();
}

class _ParentProfileScreenState extends State<ParentProfileScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _successMessage;

  List<_LinkedChild> _children = [];

  // Form controllers
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _countryController = TextEditingController();
  final _cityStateController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _childNameController = TextEditingController();
  final _relationshipController = TextEditingController();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Profile image
  File? _selectedImage;
  final ImagePicker _imagePicker = ImagePicker();

  // Password visibility
  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  // Edit mode
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _initializeFormData();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _countryController.dispose();
    _cityStateController.dispose();
    _postalCodeController.dispose();
    _childNameController.dispose();
    _relationshipController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _initializeFormData() {
    final user = AuthService().currentUser;
    print('DEBUG FORM: Initializing form data with user: $user');
    if (user != null) {
      print('DEBUG FORM: Setting form fields:');
      print('  firstName: "${user.firstName}"');
      print('  lastName: "${user.lastName}"');
      print('  phone: "${user.phone ?? ''}"');
      print('  country: "${user.country ?? ''}"');
      print('  cityState: "${user.cityState ?? ''}"');
      print('  postalCode: "${user.postalCode ?? ''}"');

      _firstNameController.text = user.firstName;
      _lastNameController.text = user.lastName;
      _phoneController.text = user.phone ?? '';
      _countryController.text = user.country ?? '';
      _cityStateController.text = user.cityState ?? '';
      _postalCodeController.text = user.postalCode ?? '';
      _childNameController.text = user.childName ?? '';
      _relationshipController.text = user.relationship ?? '';

      print('DEBUG FORM: Form fields updated');
    } else {
      print('DEBUG FORM: No user data available');
    }
  }

  Future<void> _loadData() async {
    try {
      setState(() {
        _loading = true;
        _error = null;
      });

      // Use new API to get children
      final children = await ApiService().getMyChildren();

      if (!mounted) return;
      setState(() {
        _children = children.map<_LinkedChild>((child) {
          final student = child['student'] as Map<String, dynamic>?;
          final name =
              '${student?['firstName'] ?? ''} ${student?['lastName'] ?? ''}'
                  .trim();
          final grade = student?['grade'] as String? ?? '';
          final studentId =
              student?['id'] as String? ?? child['studentId'] as String? ?? '';
          return _LinkedChild(
            name: name,
            grade: grade,
            school: '',
            studentId: studentId,
          );
        }).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = userMessage(e);
        _loading = false;
      });
    }
  }

  String get _initials {
    final user = AuthService().currentUser;
    if (user == null) return '??';
    final f = user.firstName;
    final l = user.lastName;
    return '${f.isNotEmpty ? f[0] : ''}${l.isNotEmpty ? l[0] : ''}'
        .toUpperCase();
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, userMessage(e, fallback: 'Failed to pick image: '));
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    // Validate password fields if changing password
    if (_newPasswordController.text.isNotEmpty) {
      if (_currentPasswordController.text.isEmpty) {
        setState(() {
          _error = 'Current password is required to set a new password';
        });
        return;
      }

      if (_newPasswordController.text != _confirmPasswordController.text) {
        setState(() {
          _error = 'New passwords do not match';
        });
        return;
      }

      if (_newPasswordController.text.length < 6) {
        setState(() {
          _error = 'New password must be at least 6 characters';
        });
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
      _successMessage = null;
    });

    try {
      // Prepare update data
      final updateData = <String, dynamic>{};

      // Add basic profile fields
      final user = AuthService().currentUser;
      if (user != null) {
        print('DEBUG: Current user data:');
        print('  firstName: "${user.firstName}"');
        print('  lastName: "${user.lastName}"');
        print('  phone: "${user.phone ?? ''}"');
        print('  country: "${user.country ?? ''}"');
        print('  cityState: "${user.cityState ?? ''}"');
        print('  postalCode: "${user.postalCode ?? ''}"');

        print('DEBUG: Form data:');
        print('  firstName: "${_firstNameController.text.trim()}"');
        print('  lastName: "${_lastNameController.text.trim()}"');
        print('  phone: "${_phoneController.text.trim()}"');
        print('  country: "${_countryController.text.trim()}"');
        print('  cityState: "${_cityStateController.text.trim()}"');
        print('  postalCode: "${_postalCodeController.text.trim()}"');

        if (_firstNameController.text.trim() != user.firstName) {
          updateData['firstName'] = _firstNameController.text.trim();
          print(
            'DEBUG: Adding firstName to update: "${_firstNameController.text.trim()}"',
          );
        }
        if (_lastNameController.text.trim() != user.lastName) {
          updateData['lastName'] = _lastNameController.text.trim();
          print(
            'DEBUG: Adding lastName to update: "${_lastNameController.text.trim()}"',
          );
        }
        if (_phoneController.text.trim() != (user.phone ?? '')) {
          updateData['phone'] = _phoneController.text.trim();
          print(
            'DEBUG: Adding phone to update: "${_phoneController.text.trim()}"',
          );
        }
        if (_countryController.text.trim() != (user.country ?? '')) {
          updateData['country'] = _countryController.text.trim();
          print(
            'DEBUG: Adding country to update: "${_countryController.text.trim()}"',
          );
        }
        if (_cityStateController.text.trim() != (user.cityState ?? '')) {
          updateData['cityState'] = _cityStateController.text.trim();
          print(
            'DEBUG: Adding cityState to update: "${_cityStateController.text.trim()}"',
          );
        }
        if (_postalCodeController.text.trim() != (user.postalCode ?? '')) {
          updateData['postalCode'] = _postalCodeController.text.trim();
          print(
            'DEBUG: Adding postalCode to update: "${_postalCodeController.text.trim()}"',
          );
        }
        // childName and relationship are not part of /users/me update spec
      }

      // Profile image file id
      if (_selectedImage != null) {
        print('DEBUG: Uploading profile image...');
        final profileImageFileId = await ApiService().uploadProfileImage(
          _selectedImage!,
        );
        updateData['profileImageFileId'] = profileImageFileId;
        print('DEBUG: Profile image uploaded with ID: $profileImageFileId');
      }

      print('DEBUG: Final update data: $updateData');

      if (updateData.isNotEmpty) {
        print('DEBUG: Calling API updateProfile...');
        final response = await ApiService().updateProfile(updateData);
        print('DEBUG: API response: $response');
      }

      // Handle password change separately if needed
      if (_newPasswordController.text.isNotEmpty) {
        print('DEBUG: Calling API changePassword...');
        await ApiService().changePassword(
          _currentPasswordController.text,
          _newPasswordController.text,
        );
        print('DEBUG: Password changed successfully');
      }

      if (updateData.isNotEmpty || _newPasswordController.text.isNotEmpty) {
        // Refresh profile data after any profile updates
        if (updateData.isNotEmpty || _newPasswordController.text.isNotEmpty) {
          print('DEBUG: Refreshing user data...');
          await AuthService().fetchMe();
          print('DEBUG: User data refreshed');
          print(
            'DEBUG: Updated profileImagePath: "${AuthService().currentUser?.profileImagePath}"',
          );

          // Force UI rebuild with updated data
          setState(() {
            // Re-initialize form data with updated user data
            _initializeFormData();
          });
          print('DEBUG: UI updated with new user data');
        }

        setState(() {
          _successMessage = 'Profile updated successfully';
          _isEditing = false;
          _selectedImage = null;
          // Clear password fields
          _currentPasswordController.clear();
          _newPasswordController.clear();
          _confirmPasswordController.clear();
          // Force rebuild to show updated data
        });
      } else {
        setState(() {
          _error = 'No changes to save';
        });
      }
    } catch (e) {
      setState(() {
        _error = userMessage(e, fallback: 'Failed to update profile.');
      });
    } finally {
      setState(() {
        _saving = false;
      });
    }
  }

  void _cancelEdit() {
    setState(() {
      _isEditing = false;
      _error = null;
      _successMessage = null;
      _selectedImage = null;
      // Reset form data
      _initializeFormData();
      // Clear password fields
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    });
  }

  Future<void> _onBackPressed() async {
    if (_isEditing) {
      _cancelEdit();
      return;
    }
    if (!widget.isTabView && Navigator.of(context).canPop()) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canPop = Navigator.of(context).canPop() && !widget.isTabView;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _onBackPressed();
      },
      child: Scaffold(
        appBar: AppBar(
          elevation: 0,
          automaticallyImplyLeading: false,
          leading: _isEditing
              ? IconButton(
                  onPressed: _cancelEdit,
                  icon: const Icon(Icons.arrow_back),
                )
              : canPop
              ? IconButton(
                  onPressed: _onBackPressed,
                  icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                )
              : null,
          title: Text(
            _isEditing ? 'Edit Profile' : 'My Profile',
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
          actions: [
            if (!_isEditing)
              IconButton(
                onPressed: () {
                  setState(() {
                    _isEditing = true;
                    _error = null;
                    _successMessage = null;
                  });
                },
                icon: const Icon(Icons.edit),
              ),
          ],
        ),
        body: RolePageBackground(
          flavor: RoleThemeFlavor.parent,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: SkeletonProfileHeader(),
                )
              : _error != null && !_isEditing
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadData,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Show messages
                        if (_error != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.red.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (_successMessage != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.green.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              _successMessage!,
                              style: const TextStyle(color: Colors.green),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        _buildAvatarSection(),
                        const SizedBox(height: 24),

                        if (_isEditing) ...[
                          _buildEditForm(),
                        ] else ...[
                          _buildSectionTitle('Personal Information'),
                          const SizedBox(height: 12),
                          _buildPersonalInfoCard(),
                          const SizedBox(height: 24),
                          _buildSectionTitle('Linked Children'),
                          const SizedBox(height: 12),
                          if (_children.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: Text(
                                  'No children linked',
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ..._children.map(_buildChildCard),
                          const SizedBox(height: 24),
                          _buildActionButtons(),
                        ],
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildAvatarSection() {
    final theme = Theme.of(context);
    final user = AuthService().currentUser;
    final fileId = user?.profileImageFileId;

    print('DEBUG AVATAR: Building avatar with:');
    print('  profileImageFileId: "${user?.profileImageFileId}"');
    print('  selectedImage: $_selectedImage');

    // Construct download URL directly from fileId
    // Note: fileBaseUrl doesn't include /api, so we need to add it
    final imageUrl = fileId != null && fileId.isNotEmpty
        ? '${ApiConstants.fileBaseUrl}/files/$fileId/download'
        : null;

    if (imageUrl != null) {
      print('  Image URL: "$imageUrl"');
    }

    return Center(
      child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                backgroundImage: _selectedImage != null
                    ? FileImage(_selectedImage!)
                    : (imageUrl != null ? NetworkImage(imageUrl) : null),
                onBackgroundImageError: imageUrl != null
                    ? (exception, stackTrace) {
                        print(
                          'DEBUG AVATAR: Failed to load profile image: $exception',
                        );
                      }
                    : null,
                child: (_selectedImage == null && imageUrl == null)
                    ? Text(
                        _initials,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      )
                    : null,
              ),
              if (_isEditing)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    onTap: _pickImage,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.camera_alt,
                        color: Theme.of(context).colorScheme.surface,
                        size: 16,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            user?.fullName ?? '',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            user?.email ?? '',
            style: TextStyle(
              fontSize: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Personal Details'),
        const SizedBox(height: 12),

        // First Name
        TextFormField(
          controller: _firstNameController,
          decoration: const InputDecoration(
            labelText: 'First Name',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.person_outline),
          ),
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          validator: Validators.text(label: 'First name', min: 1, max: 60),
        ),
        const SizedBox(height: 16),

        // Last Name
        TextFormField(
          controller: _lastNameController,
          decoration: const InputDecoration(
            labelText: 'Last Name',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.person_outline),
          ),
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          validator: Validators.text(label: 'Last name', min: 1, max: 60),
        ),
        const SizedBox(height: 16),

        // Phone
        TextFormField(
          controller: _phoneController,
          decoration: const InputDecoration(
            labelText: 'Phone Number',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.phone),
          ),
          keyboardType: TextInputType.phone,
          validator: Validators.phone(),
        ),
        const SizedBox(height: 24),

        _buildSectionTitle('Address'),
        const SizedBox(height: 12),

        // Country
        TextFormField(
          controller: _countryController,
          decoration: const InputDecoration(
            labelText: 'Country',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.public),
          ),
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          validator: Validators.text(
            label: 'Country',
            max: 60,
            requiredField: false,
          ),
        ),
        const SizedBox(height: 16),

        // City / State
        TextFormField(
          controller: _cityStateController,
          decoration: const InputDecoration(
            labelText: 'City / State',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.location_city),
          ),
          textCapitalization: TextCapitalization.words,
          maxLength: 80,
          validator: Validators.text(
            label: 'City / State',
            max: 80,
            requiredField: false,
          ),
        ),
        const SizedBox(height: 16),

        // Postal Code
        TextFormField(
          controller: _postalCodeController,
          decoration: const InputDecoration(
            labelText: 'Postal Code',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.markunread_mailbox_outlined),
          ),
          keyboardType: TextInputType.number,
          maxLength: 16,
          validator: Validators.text(
            label: 'Postal code',
            max: 16,
            requiredField: false,
          ),
        ),
        const SizedBox(height: 24),

        // Password section
        _buildSectionTitle('Change Password (Optional)'),
        const SizedBox(height: 12),

        TextFormField(
          controller: _currentPasswordController,
          decoration: InputDecoration(
            labelText: 'Current Password',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  _showCurrentPassword = !_showCurrentPassword;
                });
              },
              icon: Icon(
                _showCurrentPassword ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
          obscureText: !_showCurrentPassword,
        ),
        const SizedBox(height: 16),

        TextFormField(
          controller: _newPasswordController,
          decoration: InputDecoration(
            labelText: 'New Password',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  _showNewPassword = !_showNewPassword;
                });
              },
              icon: Icon(
                _showNewPassword ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
          obscureText: !_showNewPassword,
        ),
        const SizedBox(height: 16),

        TextFormField(
          controller: _confirmPasswordController,
          decoration: InputDecoration(
            labelText: 'Confirm New Password',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  _showConfirmPassword = !_showConfirmPassword;
                });
              },
              icon: Icon(
                _showConfirmPassword ? Icons.visibility_off : Icons.visibility,
              ),
            ),
          ),
          obscureText: !_showConfirmPassword,
        ),
        const SizedBox(height: 24),

        // Action buttons
        Row(
          children: [
            Expanded(
              child: AppOutlinedButton(
                label: 'Cancel',
                onPressed: _saving ? null : _cancelEdit,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton(
                label: 'Save Changes',
                icon: Icons.save,
                loading: _saving,
                onPressed: _saving ? null : _saveProfile,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    final theme = Theme.of(context);
    return Text(
      title,
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.onSurface,
      ),
    );
  }

  Widget _buildPersonalInfoCard() {
    final theme = Theme.of(context);
    final user = AuthService().currentUser;

    print('DEBUG UI: Building personal info card with user data:');
    print('  user: $user');
    print('  user?.phone: "${user?.phone}"');
    print('  user?.country: "${user?.country}"');
    print('  user?.cityState: "${user?.cityState}"');
    print('  user?.postalCode: "${user?.postalCode}"');

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          _buildInfoRow(
            icon: Icons.person_outline,
            label: 'Full Name',
            value: user?.fullName ?? '',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.email_outlined,
            label: 'Email',
            value: user?.email ?? '',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.phone_outlined,
            label: 'Phone',
            value: user?.phone ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.public,
            label: 'Country',
            value: user?.country ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.location_city,
            label: 'City/State',
            value: user?.cityState ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.markunread_mailbox,
            label: 'Postal Code',
            value: user?.postalCode ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.child_care_outlined,
            label: 'Child Name',
            value: user?.childName ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.family_restroom_outlined,
            label: 'Relationship',
            value: user?.relationship ?? 'Not provided',
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          _buildInfoRow(
            icon: Icons.badge_outlined,
            label: 'Role',
            value: 'Parent',
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChildCard(_LinkedChild child) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: child.studentId.isNotEmpty
          ? () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ParentStudentInfoScreen(
                    childName: child.name,
                    studentUserId: child.studentId,
                  ),
                ),
              );
            }
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.secondary.withValues(alpha: 0.12),
              child: Text(
                child.name
                    .split(' ')
                    .map((p) => p.isNotEmpty ? p[0] : '')
                    .take(2)
                    .join(),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.secondary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    child.grade,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (child.studentId.isNotEmpty)
              Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: AppColors.secondary.withValues(alpha: 0.6),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Logout'),
                  content: const Text('Are you sure you want to logout?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text(
                        'Logout',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true && mounted) {
                await AuthService().logout();
                if (!mounted) return;
                Navigator.pushReplacementNamed(context, RouteNames.login);
              }
            },
            icon: const Icon(Icons.logout, size: 18, color: Colors.red),
            label: const Text('Logout', style: TextStyle(color: Colors.red)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: Colors.red),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LinkedChild {
  final String name;
  final String grade;
  final String school;
  final String studentId;

  _LinkedChild({
    required this.name,
    required this.grade,
    required this.school,
    required this.studentId,
  });
}

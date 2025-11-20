import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

import 'firebase_options.dart';



void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    print("Firebase initialized successfully");
  } catch (e) {
    print("Error initializing Firebase: $e");
  }

  runApp(POSApp());
}

class POSApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS System',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        useMaterial3: true,
      ),
      home: LoginPage(), // Start with LoginPage directly for now
      debugShowCheckedModeBanner: false,
    );
  }
}

// Auth Wrapper to handle authentication state
class AuthWrapper extends StatefulWidget {
  @override
  _AuthWrapperState createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final AuthService _authService = AuthService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authService.userStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingScreen();
        }

        if (snapshot.hasData && snapshot.data != null) {
          // User is logged in, fetch user data and show home screen
          return FutureBuilder<Map<String, dynamic>?>(
            future: _authService.checkExistingAuth(),
            builder: (context, userDataSnapshot) {
              if (userDataSnapshot.connectionState == ConnectionState.waiting) {
                return _buildLoadingScreen();
              }

              if (userDataSnapshot.hasData && userDataSnapshot.data != null) {
                return HomeScreen(userData: userDataSnapshot.data!);
              } else {
                // If we can't fetch user data, show login page
                return LoginPage();
              }
            },
          );
        } else {
          // User is not logged in, show login page
          return LoginPage();
        }
      },
    );
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SpinKitThreeBounce(
              color: Colors.blue.shade700,
              size: 30,
            ),
            SizedBox(height: 20),
            Text(
              'Loading...',
              style: GoogleFonts.poppins(
                color: Colors.blue.shade700,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Auth Service to handle authentication logic
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Check if user is logged in
  Stream<User?> get userStream => _auth.authStateChanges();

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Check authentication state on app start
  Future<Map<String, dynamic>?> checkExistingAuth() async {
    try {
      User? user = _auth.currentUser;

      if (user != null) {
        // User is authenticated, fetch their data
        print('User already logged in: ${user.email}');
        return await _fetchUserData(user);
      }

      print('No user logged in');
      return null;
    } catch (e) {
      print('Error checking existing auth: $e');
      return null;
    }
  }

  // Sign in method
  Future<Map<String, dynamic>> signInWithEmailAndPassword(
      String email,
      String password
      ) async {
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      if (userCredential.user != null) {
        print('User signed in successfully: ${userCredential.user!.email}');
        return await _fetchUserData(userCredential.user!);
      }

      throw FirebaseAuthException(code: 'user-not-found');
    } on FirebaseAuthException catch (e) {
      print('Sign in error: ${e.code} - ${e.message}');
      rethrow;
    }
  }

  // Sign out method
  Future<void> signOut() async {
    try {
      await _auth.signOut();
      print('User signed out successfully');
    } catch (e) {
      print('Error signing out: $e');
      rethrow;
    }
  }

  // Fetch user data from Firestore
  Future<Map<String, dynamic>> _fetchUserData(User user) async {
    try {
      print('Fetching user data for: ${user.uid}');

      // Try to fetch user data using UID as document ID
      final userDoc = await _firestore.collection('users').doc(user.uid).get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        print('User data found with UID');
        return userData;
      }

      // If not found with UID, try with email as document ID
      final emailDoc = await _firestore.collection('users').doc(user.email).get();

      if (emailDoc.exists) {
        final userData = emailDoc.data() as Map<String, dynamic>;
        print('User data found with email');
        return userData;
      }

      // If user document doesn't exist, create a basic one
      print('Creating default user data');
      return await _createDefaultUserData(user);
    } catch (e) {
      print('Error fetching user data: $e');
      // Return default user data if Firestore fails
      return {
        'name': user.displayName ?? user.email?.split('@').first ?? 'User',
        'email': user.email,
        'role': 'user',
        'pos': false,
        'kitchen_screen': false,
        'dashboard': true,
      };
    }
  }

  Future<Map<String, dynamic>> _createDefaultUserData(User user) async {
    final defaultUserData = {
      'name': user.displayName ?? user.email?.split('@').first ?? 'User',
      'email': user.email,
      'role': 'user',
      'pos': false,
      'kitchen_screen': false,
      'dashboard': true,
      'createdAt': FieldValue.serverTimestamp(),
    };

    try {
      await _firestore.collection('users').doc(user.uid).set(defaultUserData);
      print('Default user data created successfully');
    } catch (e) {
      print('Error saving user data: $e');
    }

    return defaultUserData;
  }

  // Password reset
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      print('Password reset email sent to: $email');
    } catch (e) {
      print('Error sending password reset: $e');
      rethrow;
    }
  }
}

class LoginPage extends StatefulWidget {
  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _checkExistingAuth();
  }

  void _checkExistingAuth() async {
    // This is just to demonstrate that auth state is being checked
    // The AuthWrapper already handles this, but we can show a message
    final existingAuth = await _authService.checkExistingAuth();
    if (existingAuth != null) {
      print('Auth check: User is already authenticated');
    } else {
      print('Auth check: No existing authentication found');
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final userData = await _authService.signInWithEmailAndPassword(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );

      _navigateToHomeScreen(userData);
    } on FirebaseAuthException catch (e) {
      _handleAuthError(e);
    } catch (e) {
      setState(() {
        _errorMessage = 'An unexpected error occurred. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _handleAuthError(FirebaseAuthException e) {
    String errorMessage;
    switch (e.code) {
      case 'user-not-found':
        errorMessage = 'No user found with this email.';
        break;
      case 'wrong-password':
        errorMessage = 'Incorrect password. Please try again.';
        break;
      case 'invalid-email':
        errorMessage = 'Invalid email address format.';
        break;
      case 'user-disabled':
        errorMessage = 'This account has been disabled.';
        break;
      case 'too-many-requests':
        errorMessage = 'Too many attempts. Please try again later.';
        break;
      case 'network-request-failed':
        errorMessage = 'Network error. Please check your connection.';
        break;
      default:
        errorMessage = 'An error occurred. Please try again.';
    }
    setState(() {
      _errorMessage = errorMessage;
    });
  }

  void _navigateToHomeScreen(Map<String, dynamic> userData) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => HomeScreen(userData: userData),
      ),
    );
  }

  void _resetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please enter your email address to reset password.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please enter a valid email address.'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.resetPassword(email);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Password reset email sent to $email'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 5),
        ),
      );
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      switch (e.code) {
        case 'user-not-found':
          errorMessage = 'No user found with this email address.';
          break;
        case 'invalid-email':
          errorMessage = 'Invalid email address format.';
          break;
        default:
          errorMessage = 'Error sending reset email. Please try again.';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('An error occurred. Please try again.'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24.0),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildHeader(),
                  SizedBox(height: 40),
                  _buildLoginCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: Colors.blue.shade700,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.blue.shade200,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.point_of_sale,
            size: 50,
            color: Colors.white,
          ),
        ),
        SizedBox(height: 24),
        Text(
          'POS System',
          style: GoogleFonts.poppins(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade700,
            letterSpacing: -0.5,
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Point of Sale Management',
          style: GoogleFonts.poppins(
            fontSize: 16,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildLoginCard() {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      shadowColor: Colors.blue.shade100,
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              if (_errorMessage != null) ...[
                _buildErrorMessage(),
                SizedBox(height: 20),
              ],
              _buildEmailField(),
              SizedBox(height: 20),
              _buildPasswordField(),
              SizedBox(height: 16),
              _buildForgotPassword(),
              SizedBox(height: 30),
              _buildLoginButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade600, size: 20),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.poppins(
                color: Colors.red.shade800,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailField() {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: 'Email Address',
        prefixIcon: Icon(Icons.email_outlined, color: Colors.blue.shade700),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.blue.shade700, width: 2),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      ),
      style: GoogleFonts.poppins(fontSize: 16),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter your email address';
        }
        if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
          return 'Please enter a valid email address';
        }
        return null;
      },
    );
  }

  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: 'Password',
        prefixIcon: Icon(Icons.lock_outline, color: Colors.blue.shade700),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: Colors.grey.shade600,
          ),
          onPressed: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.blue.shade700, width: 2),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      ),
      style: GoogleFonts.poppins(fontSize: 16),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter your password';
        }
        if (value.length < 6) {
          return 'Password must be at least 6 characters';
        }
        return null;
      },
      onFieldSubmitted: (_) => _login(),
    );
  }

  Widget _buildForgotPassword() {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _isLoading ? null : _resetPassword,
        style: TextButton.styleFrom(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        ),
        child: Text(
          'Forgot Password?',
          style: GoogleFonts.poppins(
            color: Colors.blue.shade600,
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _login,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.blue.shade700,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 4,
          shadowColor: Colors.blue.shade200,
        ),
        child: _isLoading
            ? Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SpinKitThreeBounce(
              color: Colors.white,
              size: 20,
            ),
            SizedBox(width: 12),
            Text(
              'Signing In...',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        )
            : Text(
          'SIGN IN',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final Map<String, dynamic> userData;

  const HomeScreen({Key? key, required this.userData}) : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  late List<Widget> _screens;
  late List<BottomNavigationBarItem> _navItems;
  final AuthService _authService = AuthService();

  @override
  void initState() {
    super.initState();
    _initializeScreens();
    _initializeNavItems();
  }

  void _initializeScreens() {
    _screens = [];

    // Always show Dashboard as first screen
    _screens.add(DashboardScreen(
      userData: widget.userData,
      onNewSale: _hasPosAccess ? _navigateToPOS : null,
      onViewOrders: _hasKitchenAccess ? _navigateToKitchen : null,
    ));

    // Add POS Screen if user has permission
    if (_hasPosAccess) {
      _screens.add(POSScreen(userData: widget.userData));
    }

    // Add Kitchen Screen if user has permission
    if (_hasKitchenAccess) {
      _screens.add(KitchenScreen(userData: widget.userData));
    }

    // Add Analytics Dashboard
    _screens.add(AnalyticsDashboard(userData: widget.userData));
  }

  void _initializeNavItems() {
    _navItems = [];

    // Dashboard (always first)
    _navItems.add(
      BottomNavigationBarItem(
        icon: Icon(Icons.dashboard),
        label: 'Dashboard',
      ),
    );

    // Add POS navigation item if user has permission
    if (_hasPosAccess) {
      _navItems.add(
        BottomNavigationBarItem(
          icon: Icon(Icons.point_of_sale),
          label: 'POS',
        ),
      );
    }

    // Add Kitchen navigation item if user has permission
    if (_hasKitchenAccess) {
      _navItems.add(
        BottomNavigationBarItem(
          icon: Icon(Icons.kitchen),
          label: 'Kitchen',
        ),
      );
    }

    // Add Analytics navigation item
    _navItems.add(
      BottomNavigationBarItem(
        icon: Icon(Icons.analytics),
        label: 'Analytics',
      ),
    );
  }

  bool get _hasPosAccess => widget.userData['pos'] == true;
  bool get _hasKitchenAccess => widget.userData['kitchen_screen'] == true;

  void _navigateToPOS() {
    // Find the index of POS screen
    int posIndex = _navItems.indexWhere((item) => item.label == 'POS');
    if (posIndex != -1) {
      setState(() {
        _currentIndex = posIndex;
      });
    }
  }

  void _navigateToKitchen() {
    // Find the index of Kitchen screen
    int kitchenIndex = _navItems.indexWhere((item) => item.label == 'Kitchen');
    if (kitchenIndex != -1) {
      setState(() {
        _currentIndex = kitchenIndex;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _buildAppBarTitle(),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'logout') {
                _logout();
              } else if (value == 'profile') {
                _showProfile();
              }
            },
            itemBuilder: (BuildContext context) {
              return [
                PopupMenuItem<String>(
                  value: 'profile',
                  child: Row(
                    children: [
                      Icon(Icons.person, color: Colors.blue),
                      SizedBox(width: 8),
                      Text('Profile'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Logout'),
                    ],
                  ),
                ),
              ];
            },
          ),
        ],
      ),
      body: _screens.isNotEmpty ? _screens[_currentIndex] : _buildAccessDenied(),
      bottomNavigationBar: _navItems.length > 1 ? _buildBottomNavBar() : null,
    );
  }

  Widget _buildAppBarTitle() {
    String currentScreen = '';
    if (_currentIndex < _navItems.length) {
      currentScreen = _navItems[_currentIndex].label ?? '';
    }

    return Text(
      '${widget.userData['name'] ?? 'User'} - $currentScreen',
      style: GoogleFonts.poppins(
        fontWeight: FontWeight.w500,
      ),
    );
  }

  Widget _buildBottomNavBar() {
    return BottomNavigationBar(
      currentIndex: _currentIndex,
      onTap: (index) {
        setState(() {
          _currentIndex = index;
        });
      },
      items: _navItems,
      selectedItemColor: Colors.blue.shade700,
      unselectedItemColor: Colors.grey.shade600,
      backgroundColor: Colors.white,
      selectedLabelStyle: GoogleFonts.poppins(fontWeight: FontWeight.w500),
      unselectedLabelStyle: GoogleFonts.poppins(),
      type: BottomNavigationBarType.fixed,
      elevation: 4,
    );
  }

  Widget _buildAccessDenied() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 80, color: Colors.red),
          SizedBox(height: 20),
          Text(
            'Access Denied',
            style: GoogleFonts.poppins(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.red,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'No permissions granted for this account',
            style: GoogleFonts.poppins(fontSize: 16),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 20),
          ElevatedButton(
            onPressed: _logout,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
            ),
            child: Text('Logout'),
          ),
        ],
      ),
    );
  }

  void _logout() async {
    try {
      await _authService.signOut();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => LoginPage()),
            (route) => false,
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error signing out: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showProfile() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'User Profile',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildProfileItem('Name', widget.userData['name'] ?? 'N/A'),
            _buildProfileItem('Role', widget.userData['role'] ?? 'N/A'),
            _buildProfileItem('Email', widget.userData['email'] ?? 'N/A'),
            SizedBox(height: 16),
            Text(
              'Permissions:',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade700,
              ),
            ),
            SizedBox(height: 8),
            _buildPermissionItem('POS Access', _hasPosAccess),
            _buildPermissionItem('Kitchen Display', _hasKitchenAccess),
            _buildPermissionItem('Analytics Dashboard', true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Close',
              style: GoogleFonts.poppins(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileItem(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w500),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionItem(String permission, bool hasAccess) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            hasAccess ? Icons.check_circle : Icons.cancel,
            color: hasAccess ? Colors.green : Colors.red,
            size: 16,
          ),
          SizedBox(width: 8),
          Text(
            permission,
            style: GoogleFonts.poppins(
              color: hasAccess ? Colors.green : Colors.red,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

// New Dashboard Screen with 4 Options
class DashboardScreen extends StatelessWidget {
  final Map<String, dynamic> userData;
  final VoidCallback? onNewSale;
  final VoidCallback? onViewOrders;

  const DashboardScreen({
    Key? key,
    required this.userData,
    this.onNewSale,
    this.onViewOrders,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Welcome Header
            Card(
              elevation: 4,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(Icons.point_of_sale, size: 40, color: Colors.blue.shade700),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome, ${userData['name'] ?? 'User'}!',
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade700,
                            ),
                          ),
                          Text(
                            'POS System Dashboard',
                            style: GoogleFonts.poppins(
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),

            // Quick Actions Grid
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 1.1,
                children: [
                  _buildDashboardCard(
                    'New Sale',
                    Icons.add_shopping_cart,
                    Colors.green,
                    onNewSale,
                    enabled: onNewSale != null,
                  ),
                  _buildDashboardCard(
                    'Kitchen Orders',
                    Icons.kitchen,
                    Colors.orange,
                    onViewOrders,
                    enabled: onViewOrders != null,
                  ),
                  _buildDashboardCard(
                    'View Reports',
                    Icons.analytics,
                    Colors.purple,
                        () {
                      // Navigate to analytics
                      // This would be handled by the bottom nav
                    },
                    enabled: true,
                  ),
                  _buildDashboardCard(
                    'Manage Products',
                    Icons.inventory_2,
                    Colors.blue,
                        () {
                      // Show product management dialog
                      _showProductManagement(context);
                    },
                    enabled: true,
                  ),
                ],
              ),
            ),

            // Quick Stats
            SizedBox(height: 16),
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildQuickStat('Today\'s Sales', '\$1,234', Colors.green),
                    _buildQuickStat('Orders', '24', Colors.blue),
                    _buildQuickStat('Customers', '18', Colors.orange),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardCard(String title, IconData icon, Color color, VoidCallback? onTap, {bool enabled = true}) {
    return Card(
      elevation: 4,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: enabled ? color.withOpacity(0.1) : Colors.grey.shade100,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 40,
                color: enabled ? color : Colors.grey.shade400,
              ),
              SizedBox(height: 12),
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: enabled ? color : Colors.grey.shade400,
                ),
                textAlign: TextAlign.center,
              ),
              if (!enabled) ...[
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'No Access',
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        SizedBox(height: 4),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  void _showProductManagement(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Product Management'),
        content: Text('Product management features will be implemented here.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Close'),
          ),
        ],
      ),
    );
  }
}


class POSScreen extends StatefulWidget {
  final Map<String, dynamic> userData;

  const POSScreen({Key? key, required this.userData}) : super(key: key);

  @override
  _POSScreenState createState() => _POSScreenState();
}

class _POSScreenState extends State<POSScreen> {
  int _selectedTab = 0;
  final List<CartItem> _cartItems = [];
  double _taxRate = 0.13;
  double _discount = 0.0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: Column(
          children: [
            // Header with quick stats
            Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.white,
              child: Row(
                children: [
                  Icon(Icons.point_of_sale, color: Colors.blue.shade700, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'Point of Sale',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Spacer(),
                  _buildQuickInfo('Cart', _cartItems.length.toString()),
                  SizedBox(width: 12),
                  _buildQuickInfo('Total', '\$${_getTotal().toStringAsFixed(2)}'),
                ],
              ),
            ),

            Expanded(
              child: Row(
                children: [
                  // Products Section
                  Expanded(
                    flex: 3,
                    child: _buildProductsSection(),
                  ),

                  // Cart Section
                  Expanded(
                    flex: 2,
                    child: _buildCartSection(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickInfo(String label, String value) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              color: Colors.blue.shade700,
              fontSize: 14,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsSection() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Category Tabs
          Container(
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                SizedBox(width: 8),
                _buildCategoryTab('All', 0),
                _buildCategoryTab('Food', 1),
                _buildCategoryTab('Drinks', 2),
                _buildCategoryTab('Desserts', 3),
                _buildCategoryTab('Specials', 4),
                SizedBox(width: 8),
              ],
            ),
          ),

          // Search Bar
          Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search products...',
                  prefixIcon: Icon(Icons.search, size: 20),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                ),
                onChanged: (value) {
                  setState(() {});
                },
              ),
            ),
          ),

          // Products Grid
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: _buildProductsGrid(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsGrid() {
    final filteredProducts = _getFilteredProducts();

    if (filteredProducts.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_off, size: 50, color: Colors.grey.shade300),
              SizedBox(height: 12),
              Text(
                'No products found',
                style: GoogleFonts.poppins(
                  color: Colors.grey.shade500,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 4),
              Text(
                'Try a different search or category',
                style: GoogleFonts.poppins(
                  color: Colors.grey.shade400,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.only(bottom: 8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.75,
      ),
      itemCount: filteredProducts.length,
      itemBuilder: (context, index) {
        final product = filteredProducts[index];
        return _buildProductCard(product);
      },
    );
  }

  Widget _buildCategoryTab(String label, int index) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: ElevatedButton(
        onPressed: () {
          setState(() {
            _selectedTab = index;
          });
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: _selectedTab == index ? Colors.blue.shade700 : Colors.grey.shade100,
          foregroundColor: _selectedTab == index ? Colors.white : Colors.grey.shade700,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          minimumSize: Size(0, 0),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildProductCard(Product product) {
    return Card(
      elevation: 1,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => _addToCart(product),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Image Placeholder
              Container(
                height: 50,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Center(
                  child: _getProductIcon(product.category),
                ),
              ),
              SizedBox(height: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w500,
                        fontSize: 10,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '\$${product.price.toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                            fontSize: 10,
                          ),
                        ),
                        if (product.stock < 10)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Text(
                              'Low',
                              style: GoogleFonts.poppins(
                                fontSize: 7,
                                color: Colors.orange.shade800,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _getProductIcon(String category) {
    switch (category.toLowerCase()) {
      case 'food':
        return Icon(Icons.fastfood, color: Colors.grey.shade400, size: 20);
      case 'drinks':
        return Icon(Icons.local_drink, color: Colors.grey.shade400, size: 20);
      case 'desserts':
        return Icon(Icons.cake, color: Colors.grey.shade400, size: 20);
      case 'specials':
        return Icon(Icons.star, color: Colors.grey.shade400, size: 20);
      default:
        return Icon(Icons.shopping_bag, color: Colors.grey.shade400, size: 20);
    }
  }

  Widget _buildCartSection() {
    final double subtotal = _getSubtotal();
    final double tax = subtotal * _taxRate;
    final double total = subtotal + tax - _discount;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(left: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Column(
        children: [
          // Cart Header
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Row(
              children: [
                Icon(Icons.shopping_cart, color: Colors.blue.shade700, size: 18),
                SizedBox(width: 6),
                Text(
                  'Current Order',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Spacer(),
                Badge(
                  label: Text(
                    _cartItems.length.toString(),
                    style: TextStyle(fontSize: 10),
                  ),
                  backgroundColor: Colors.blue.shade700,
                  child: Icon(Icons.shopping_cart_checkout, size: 18),
                ),
              ],
            ),
          ),

          // Cart Items
          Expanded(
            child: _cartItems.isEmpty
                ? Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shopping_cart_outlined, size: 40, color: Colors.grey.shade300),
                    SizedBox(height: 8),
                    Text(
                      'Cart is Empty',
                      style: GoogleFonts.poppins(
                        color: Colors.grey.shade500,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      'Add items to get started',
                      style: GoogleFonts.poppins(
                        color: Colors.grey.shade400,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            )
                : ListView.builder(
              padding: EdgeInsets.all(8),
              itemCount: _cartItems.length,
              itemBuilder: (context, index) {
                return _buildCartItem(_cartItems[index]);
              },
            ),
          ),

          // Order Summary
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border(top: BorderSide(color: Colors.grey.shade300)),
            ),
            child: Column(
              children: [
                _buildSummaryRow('Subtotal', subtotal),
                _buildSummaryRow('Tax (${(_taxRate * 100).toInt()}%)', tax),
                if (_discount > 0)
                  _buildSummaryRow('Discount', -_discount),
                Divider(height: 12, thickness: 1),
                _buildSummaryRow('Total', total, isTotal: true),
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: ElevatedButton.icon(
                          onPressed: _cartItems.isEmpty ? null : _showDiscountDialog,
                          icon: Icon(Icons.discount, size: 16),
                          label: Text('Discount', style: GoogleFonts.poppins(fontSize: 11)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange.shade600,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: ElevatedButton.icon(
                          onPressed: _cartItems.isEmpty ? null : _processPayment,
                          icon: Icon(Icons.payment, size: 16),
                          label: Text('Pay', style: GoogleFonts.poppins(fontSize: 11)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6),
                SizedBox(
                  height: 32,
                  child: OutlinedButton.icon(
                    onPressed: _clearCart,
                    icon: Icon(Icons.clear, size: 14),
                    label: Text('Clear Cart', style: GoogleFonts.poppins(fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: BorderSide(color: Colors.red),
                      padding: EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(CartItem cartItem) {
    return Card(
      margin: EdgeInsets.only(bottom: 6),
      elevation: 1,
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Row(
          children: [
            // Product Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cartItem.product.name,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2),
                  Text(
                    '\$${cartItem.product.price.toStringAsFixed(2)} each',
                    style: GoogleFonts.poppins(
                      color: Colors.grey.shade600,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),

            // Quantity Controls
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.remove, size: 14),
                    onPressed: () => _updateQuantity(cartItem, cartItem.quantity - 1),
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(minWidth: 28, minHeight: 28),
                    iconSize: 14,
                  ),
                  Container(
                    width: 24,
                    child: Text(
                      cartItem.quantity.toString(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.add, size: 14),
                    onPressed: () => _updateQuantity(cartItem, cartItem.quantity + 1),
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(minWidth: 28, minHeight: 28),
                    iconSize: 14,
                  ),
                ],
              ),
            ),

            // Total Price and Remove Button
            SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '\$${(cartItem.product.price * cartItem.quantity).toStringAsFixed(2)}',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                    fontSize: 12,
                  ),
                ),
                SizedBox(height: 2),
                IconButton(
                  icon: Icon(Icons.delete, color: Colors.red, size: 16),
                  onPressed: () => _removeFromCart(cartItem),
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(minWidth: 24, minHeight: 24),
                  iconSize: 14,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, double amount, {bool isTotal = false}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              color: isTotal ? Colors.blue.shade700 : Colors.grey.shade700,
              fontSize: isTotal ? 14 : 12,
            ),
          ),
          Text(
            '\$${amount.toStringAsFixed(2)}',
            style: GoogleFonts.poppins(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              color: isTotal ? Colors.blue.shade700 : Colors.grey.shade700,
              fontSize: isTotal ? 14 : 12,
            ),
          ),
        ],
      ),
    );
  }

  // ... (Cart Management Methods remain the same as previous)
  void _addToCart(Product product) {
    setState(() {
      final existingItemIndex = _cartItems.indexWhere((item) => item.product.id == product.id);

      if (existingItemIndex != -1) {
        _cartItems[existingItemIndex].quantity++;
      } else {
        _cartItems.add(CartItem(product: product, quantity: 1));
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product.name} added to cart'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _removeFromCart(CartItem cartItem) {
    setState(() {
      _cartItems.remove(cartItem);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${cartItem.product.name} removed from cart'),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _updateQuantity(CartItem cartItem, int newQuantity) {
    setState(() {
      if (newQuantity <= 0) {
        _cartItems.remove(cartItem);
      } else {
        cartItem.quantity = newQuantity;
      }
    });
  }

  void _clearCart() {
    if (_cartItems.isEmpty) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Clear Cart'),
        content: Text('Are you sure you want to clear all items from the cart?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _cartItems.clear();
                _discount = 0.0;
              });
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Cart cleared'),
                  backgroundColor: Colors.orange,
                ),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _showDiscountDialog() {
    TextEditingController discountController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Apply Discount'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Current subtotal: \$${_getSubtotal().toStringAsFixed(2)}'),
            SizedBox(height: 12),
            TextField(
              controller: discountController,
              decoration: InputDecoration(
                labelText: 'Discount Amount',
                prefixText: '\$',
                border: OutlineInputBorder(),
                hintText: '0.00',
              ),
              keyboardType: TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final discountValue = double.tryParse(discountController.text) ?? 0.0;
              if (discountValue > _getSubtotal()) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Discount cannot exceed subtotal'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }

              setState(() {
                _discount = discountValue;
              });
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Discount applied: \$${_discount.toStringAsFixed(2)}'),
                  backgroundColor: Colors.green,
                ),
              );
            },
            child: Text('Apply'),
          ),
        ],
      ),
    );
  }

  void _processPayment() {
    final double total = _getTotal();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Process Payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Total Amount',
              style: GoogleFonts.poppins(fontSize: 14),
            ),
            Text(
              '\$${total.toStringAsFixed(2)}',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade700,
              ),
            ),
            SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  _completeSale('Credit Card');
                  Navigator.of(context).pop();
                },
                icon: Icon(Icons.credit_card),
                label: Text('Credit Card'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  _completeSale('Cash');
                  Navigator.of(context).pop();
                },
                icon: Icon(Icons.money),
                label: Text('Cash'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.cancel),
                label: Text('Cancel'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: BorderSide(color: Colors.red),
                  padding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _completeSale(String paymentMethod) {
    final double subtotal = _getSubtotal();
    final double tax = subtotal * _taxRate;
    final double total = subtotal + tax - _discount;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sale Completed Successfully!',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            Text('Payment: $paymentMethod • Total: \$${total.toStringAsFixed(2)}'),
          ],
        ),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ),
    );

    // Clear cart after successful sale
    _clearCartAfterSale();
  }

  void _clearCartAfterSale() {
    setState(() {
      _cartItems.clear();
      _discount = 0.0;
    });
  }

  // Helper Methods
  double _getSubtotal() {
    return _cartItems.fold(0, (sum, item) => sum + (item.product.price * item.quantity));
  }

  double _getTotal() {
    final subtotal = _getSubtotal();
    final tax = subtotal * _taxRate;
    return subtotal + tax - _discount;
  }

  List<Product> _getProductsForCategory() {
    final allProducts = [
      Product(id: '1', name: 'Margherita Pizza', price: 12.99, category: 'Food', stock: 15),
      Product(id: '2', name: 'Pepperoni Pizza', price: 14.99, category: 'Food', stock: 12),
      Product(id: '3', name: 'Caesar Salad', price: 8.99, category: 'Food', stock: 20),
      Product(id: '4', name: 'Chicken Burger', price: 10.99, category: 'Food', stock: 8),
      Product(id: '5', name: 'Coca Cola', price: 2.99, category: 'Drinks', stock: 50),
      Product(id: '6', name: 'Orange Juice', price: 3.99, category: 'Drinks', stock: 30),
      Product(id: '7', name: 'Chocolate Cake', price: 6.99, category: 'Desserts', stock: 10),
      Product(id: '8', name: 'Ice Cream', price: 4.99, category: 'Desserts', stock: 25),
      Product(id: '9', name: 'Daily Special', price: 15.99, category: 'Specials', stock: 5),
      Product(id: '10', name: 'Garlic Bread', price: 4.99, category: 'Food', stock: 18),
      Product(id: '11', name: 'French Fries', price: 3.99, category: 'Food', stock: 22),
      Product(id: '12', name: 'Bottled Water', price: 1.99, category: 'Drinks', stock: 40),
    ];

    if (_selectedTab == 0) return allProducts;
    final categories = ['', 'Food', 'Drinks', 'Desserts', 'Specials'];
    return allProducts.where((product) => product.category == categories[_selectedTab]).toList();
  }

  List<Product> _getFilteredProducts() {
    final products = _getProductsForCategory();
    final searchTerm = _searchController.text.toLowerCase();

    if (searchTerm.isEmpty) {
      return products;
    }

    return products.where((product) =>
        product.name.toLowerCase().contains(searchTerm)
    ).toList();
  }
}

// Data Models for POS
class Product {
  final String id;
  final String name;
  final double price;
  final String category;
  final int stock;

  Product({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
    required this.stock,
  });
}

class CartItem {
  final Product product;
  int quantity;

  CartItem({
    required this.product,
    required this.quantity,
  });
}



// Kitchen Screen
class KitchenScreen extends StatefulWidget {
  final Map<String, dynamic> userData;

  const KitchenScreen({Key? key, required this.userData}) : super(key: key);

  @override
  _KitchenScreenState createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  List<KitchenOrder> _orders = [];
  String _selectedFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadSampleOrders();
  }

  void _loadSampleOrders() {
    setState(() {
      _orders = [
        KitchenOrder(
          id: 'ORD-001',
          table: 'Table 4',
          type: OrderType.dineIn,
          items: [
            OrderItem('Margherita Pizza', 2, 'Thin crust, extra cheese'),
            OrderItem('Caesar Salad', 1, 'No croutons'),
          ],
          status: OrderStatus.preparing,
          orderTime: DateTime.now().subtract(Duration(minutes: 15)),
          priority: OrderPriority.normal,
        ),
        KitchenOrder(
          id: 'ORD-002',
          table: 'Takeaway',
          type: OrderType.takeaway,
          items: [
            OrderItem('Chicken Burger', 1, 'Spicy sauce'),
            OrderItem('French Fries', 2, ''),
          ],
          status: OrderStatus.ready,
          orderTime: DateTime.now().subtract(Duration(minutes: 8)),
          priority: OrderPriority.high,
        ),
        KitchenOrder(
          id: 'ORD-003',
          table: 'Table 2',
          type: OrderType.dineIn,
          items: [
            OrderItem('Pasta Carbonara', 1, ''),
            OrderItem('Garlic Bread', 1, 'Extra garlic'),
          ],
          status: OrderStatus.served,
          orderTime: DateTime.now().subtract(Duration(minutes: 25)),
          priority: OrderPriority.normal,
        ),
        KitchenOrder(
          id: 'ORD-004',
          table: 'Delivery',
          type: OrderType.delivery,
          items: [
            OrderItem('Pepperoni Pizza', 1, 'Well done'),
            OrderItem('Coca Cola', 2, ''),
          ],
          status: OrderStatus.preparing,
          orderTime: DateTime.now().subtract(Duration(minutes: 12)),
          priority: OrderPriority.normal,
        ),
        KitchenOrder(
          id: 'ORD-005',
          table: 'Table 1',
          type: OrderType.dineIn,
          items: [
            OrderItem('Grilled Salmon', 1, 'Lemon butter sauce'),
            OrderItem('Mashed Potatoes', 1, ''),
          ],
          status: OrderStatus.returned,
          orderTime: DateTime.now().subtract(Duration(minutes: 30)),
          priority: OrderPriority.urgent,
          returnReason: 'Undercooked salmon',
        ),
      ];
    });
  }

  List<KitchenOrder> get _filteredOrders {
    switch (_selectedFilter) {
      case 'preparing':
        return _orders.where((order) => order.status == OrderStatus.preparing).toList();
      case 'ready':
        return _orders.where((order) => order.status == OrderStatus.ready).toList();
      case 'served':
        return _orders.where((order) => order.status == OrderStatus.served).toList();
      case 'returned':
        return _orders.where((order) => order.status == OrderStatus.returned).toList();
      default:
        return _orders;
    }
  }

  void _updateOrderStatus(String orderId, OrderStatus newStatus) {
    setState(() {
      final order = _orders.firstWhere((order) => order.id == orderId);
      order.status = newStatus;
      if (newStatus == OrderStatus.ready) {
        order.readyTime = DateTime.now();
      } else if (newStatus == OrderStatus.served) {
        order.servedTime = DateTime.now();
      }
    });
  }

  void _returnOrder(String orderId, String reason) {
    setState(() {
      final order = _orders.firstWhere((order) => order.id == orderId);
      order.status = OrderStatus.returned;
      order.returnReason = reason;
    });
  }

  void _showReturnDialog(KitchenOrder order) {
    String returnReason = '';

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Return Order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Order: ${order.id}'),
            Text('Table: ${order.table}'),
            SizedBox(height: 16),
            TextField(
              decoration: InputDecoration(
                labelText: 'Return Reason',
                border: OutlineInputBorder(),
                hintText: 'Enter reason for return...',
              ),
              maxLines: 3,
              onChanged: (value) => returnReason = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (returnReason.isNotEmpty) {
                _returnOrder(order.id, returnReason);
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Order marked as returned'),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: Text('Mark Returned'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Column(
        children: [
          // Header Card
          Card(
            margin: EdgeInsets.all(16),
            elevation: 4,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.kitchen, size: 40, color: Colors.green.shade700),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kitchen Display System',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700,
                          ),
                        ),
                        Text(
                          'Real-time order management & tracking',
                          style: GoogleFonts.poppins(
                            color: Colors.grey.shade600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildStats(),
                ],
              ),
            ),
          ),

          // Filter Chips
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('All', 'all'),
                  _buildFilterChip('Preparing', 'preparing'),
                  _buildFilterChip('Ready', 'ready'),
                  _buildFilterChip('Served', 'served'),
                  _buildFilterChip('Returned', 'returned'),
                ],
              ),
            ),
          ),

          SizedBox(height: 16),

          // Orders List
          Expanded(
            child: _filteredOrders.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox, size: 60, color: Colors.grey.shade300),
                  SizedBox(height: 16),
                  Text(
                    'No orders found',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            )
                : ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filteredOrders.length,
              itemBuilder: (context, index) {
                return _buildOrderCard(_filteredOrders[index]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    final preparingCount = _orders.where((o) => o.status == OrderStatus.preparing).length;
    final readyCount = _orders.where((o) => o.status == OrderStatus.ready).length;

    return Row(
      children: [
        _buildStatItem(preparingCount.toString(), 'Preparing', Colors.orange),
        SizedBox(width: 16),
        _buildStatItem(readyCount.toString(), 'Ready', Colors.green),
      ],
    );
  }

  Widget _buildStatItem(String value, String label, Color color) {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Text(
            value,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              color: color,
              fontSize: 16,
            ),
          ),
        ),
        SizedBox(height: 4),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value) {
    return Padding(
      padding: EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: _selectedFilter == value,
        onSelected: (selected) {
          setState(() {
            _selectedFilter = selected ? value : 'all';
          });
        },
        backgroundColor: Colors.grey.shade200,
        selectedColor: Colors.green.shade100,
        checkmarkColor: Colors.green.shade700,
        labelStyle: GoogleFonts.poppins(
          fontWeight: _selectedFilter == value ? FontWeight.bold : FontWeight.normal,
          color: _selectedFilter == value ? Colors.green.shade700 : Colors.grey.shade700,
        ),
      ),
    );
  }

  Widget _buildOrderCard(KitchenOrder order) {
    final duration = DateTime.now().difference(order.orderTime);
    final minutes = duration.inMinutes;

    return Card(
      margin: EdgeInsets.only(bottom: 12),
      elevation: 2,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Order Header
            Row(
              children: [
                Container(
                  width: 4,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _getStatusColor(order.status),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            order.id,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.grey.shade800,
                            ),
                          ),
                          SizedBox(width: 8),
                          _buildOrderTypeBadge(order.type),
                          if (order.priority == OrderPriority.high || order.priority == OrderPriority.urgent)
                            _buildPriorityBadge(order.priority),
                        ],
                      ),
                      Text(
                        '${order.table} • ${_formatDuration(minutes)} ago',
                        style: GoogleFonts.poppins(
                          color: Colors.grey.shade600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildStatusBadge(order.status),
              ],
            ),

            SizedBox(height: 12),

            // Order Items
            ...order.items.map((item) => _buildOrderItem(item)).toList(),

            // Return Reason (if returned)
            if (order.status == OrderStatus.returned && order.returnReason != null)
              Container(
                margin: EdgeInsets.only(top: 8),
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning, size: 16, color: Colors.orange),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Returned: ${order.returnReason!}',
                        style: GoogleFonts.poppins(
                          color: Colors.orange.shade800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            SizedBox(height: 12),

            // Action Buttons
            _buildActionButtons(order),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderItem(OrderItem item) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: EdgeInsets.only(top: 6, right: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.quantity}x ${item.name}',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                if (item.specialInstructions.isNotEmpty)
                  Text(
                    '• ${item.specialInstructions}',
                    style: GoogleFonts.poppins(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Fixed helper methods with proper typing
  Widget _buildOrderTypeBadge(OrderType type) {
    final Map<OrderType, Map<String, dynamic>> typeConfig = {
      OrderType.dineIn: {'label': 'Dine-in', 'color': Colors.blue},
      OrderType.takeaway: {'label': 'Takeaway', 'color': Colors.orange},
      OrderType.delivery: {'label': 'Delivery', 'color': Colors.purple},
    };

    final config = typeConfig[type]!;
    final Color color = config['color'] as Color;
    final String label = config['label'] as String;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildPriorityBadge(OrderPriority priority) {
    final Map<OrderPriority, Map<String, dynamic>> priorityConfig = {
      OrderPriority.normal: {'label': 'Normal', 'color': Colors.grey},
      OrderPriority.high: {'label': 'High', 'color': Colors.orange},
      OrderPriority.urgent: {'label': 'Urgent', 'color': Colors.red},
    };

    final config = priorityConfig[priority]!;
    final Color color = config['color'] as Color;
    final String label = config['label'] as String;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.whatshot, size: 10, color: color),
          SizedBox(width: 2),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(OrderStatus status) {
    final Map<OrderStatus, Map<String, dynamic>> statusConfig = {
      OrderStatus.preparing: {'label': 'Preparing', 'color': Colors.orange},
      OrderStatus.ready: {'label': 'Ready', 'color': Colors.green},
      OrderStatus.served: {'label': 'Served', 'color': Colors.blue},
      OrderStatus.returned: {'label': 'Returned', 'color': Colors.red},
    };

    final config = statusConfig[status]!;
    final Color color = config['color'] as Color;
    final String label = config['label'] as String;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildActionButtons(KitchenOrder order) {
    return Row(
      children: [
        if (order.status == OrderStatus.preparing)
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _updateOrderStatus(order.id, OrderStatus.ready),
              icon: Icon(Icons.check_circle, size: 18),
              label: Text('Mark Ready'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade600,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        if (order.status == OrderStatus.ready)
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _updateOrderStatus(order.id, OrderStatus.served),
              icon: Icon(Icons.delivery_dining, size: 18),
              label: Text('Mark Served'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade600,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        if (order.status == OrderStatus.preparing || order.status == OrderStatus.ready)
          SizedBox(width: 8),
        if (order.status == OrderStatus.preparing || order.status == OrderStatus.ready)
          ElevatedButton.icon(
            onPressed: () => _showReturnDialog(order),
            icon: Icon(Icons.undo, size: 18),
            label: Text('Return'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade600,
              foregroundColor: Colors.white,
            ),
          ),
      ],
    );
  }

  Color _getStatusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.preparing:
        return Colors.orange;
      case OrderStatus.ready:
        return Colors.green;
      case OrderStatus.served:
        return Colors.blue;
      case OrderStatus.returned:
        return Colors.red;
    }
  }

  String _formatDuration(int minutes) {
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return '${hours}h ${remainingMinutes}m';
  }
}

// Data Models
enum OrderStatus { preparing, ready, served, returned }
enum OrderType { dineIn, takeaway, delivery }
enum OrderPriority { normal, high, urgent }

class KitchenOrder {
  final String id;
  final String table;
  final OrderType type;
  final List<OrderItem> items;
  OrderStatus status;
  final DateTime orderTime;
  final OrderPriority priority;
  DateTime? readyTime;
  DateTime? servedTime;
  String? returnReason;

  KitchenOrder({
    required this.id,
    required this.table,
    required this.type,
    required this.items,
    required this.status,
    required this.orderTime,
    required this.priority,
    this.readyTime,
    this.servedTime,
    this.returnReason,
  });
}

class OrderItem {
  final String name;
  final int quantity;
  final String specialInstructions;

  OrderItem(this.name, this.quantity, this.specialInstructions);
}

// Analytics Dashboard
class AnalyticsDashboard extends StatelessWidget {
  final Map<String, dynamic> userData;

  const AnalyticsDashboard({Key? key, required this.userData}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Business Analytics',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade700,
                  ),
                ),
              ),
              SizedBox(height: 12),

              // Date Filter
              Container(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    SizedBox(width: 4),
                    _buildDateFilter('Today', true),
                    _buildDateFilter('Week', false),
                    _buildDateFilter('Month', false),
                    _buildDateFilter('Year', false),
                    SizedBox(width: 4),
                  ],
                ),
              ),
              SizedBox(height: 12),

              // Metrics List (Single column for small screens)
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(bottom: 8),
                  children: [
                    _buildListMetricCard('Today\'s Revenue', '\$1,234.56', Icons.attach_money, Colors.green, '+12%', 'vs yesterday'),
                    SizedBox(height: 8),
                    _buildListMetricCard('Total Orders', '24', Icons.shopping_cart, Colors.blue, '+8%', 'completed today'),
                    SizedBox(height: 8),
                    _buildListMetricCard('Avg. Order Value', '\$51.44', Icons.trending_up, Colors.orange, '+5%', 'per order'),
                    SizedBox(height: 8),
                    _buildListMetricCard('Customer Count', '18', Icons.people, Colors.purple, '+15%', 'served today'),
                    SizedBox(height: 8),
                    _buildListMetricCard('Kitchen Orders', '12', Icons.kitchen, Colors.red, '+3%', 'in progress'),
                    SizedBox(height: 8),
                    _buildListMetricCard('Return Rate', '2.4%', Icons.undo, Colors.amber, '-1%', 'of total orders'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateFilter(String period, bool isActive) {
    return Padding(
      padding: EdgeInsets.only(right: 6),
      child: ElevatedButton(
        onPressed: () {},
        style: ElevatedButton.styleFrom(
          backgroundColor: isActive ? Colors.blue.shade700 : Colors.grey.shade200,
          foregroundColor: isActive ? Colors.white : Colors.grey.shade700,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          minimumSize: Size(0, 0),
        ),
        child: Text(
          period,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildListMetricCard(String title, String value, IconData icon, Color color, String trend, String subtitle) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            // Icon
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),

            // Value and Trend
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                SizedBox(height: 2),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: trend.startsWith('+') ? Colors.green.shade100 : Colors.red.shade100,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        trend.startsWith('+') ? Icons.arrow_upward : Icons.arrow_downward,
                        size: 10,
                        color: trend.startsWith('+') ? Colors.green.shade800 : Colors.red.shade800,
                      ),
                      SizedBox(width: 2),
                      Text(
                        trend,
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          color: trend.startsWith('+') ? Colors.green.shade800 : Colors.red.shade800,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}





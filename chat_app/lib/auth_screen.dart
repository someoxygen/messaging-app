import 'package:chat_app/chat_user_list_screen.dart';
import 'package:chat_app/lock_screen.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({Key? key}) : super(key: key);

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // GİRİŞ KONTROLLERİ
  final _loginUsernameController = TextEditingController();
  final _loginPasswordController = TextEditingController();

  // KAYIT KONTROLLERİ
  final _registerUsernameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();

  // Hata mesajı göstermek için
  String? _errorMessage;

  bool _loading = false;

  // Şifre alanı göz butonları için
  bool _loginObscure = true;
  bool _registerObscure = true;

  // Animasyon için
  double _loginEyeTurns = 0.0;
  double _registerEyeTurns = 0.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    _registerUsernameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      colors: [Color(0xff6a11cb), Color(0xff2575fc)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: Container(
        decoration: BoxDecoration(
          gradient: gradient,
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 60),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "Haberler",
                    style: GoogleFonts.poppins(
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "Welcome!",
                    style: GoogleFonts.poppins(
                      color: Colors.white70,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (_errorMessage != null)
                    Container(
                      padding: EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(color: Colors.white),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (_errorMessage != null) SizedBox(height: 20),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        children: [
                          TabBar(
                            controller: _tabController,
                            indicatorColor: Color(0xff2575fc),
                            labelColor: Color(0xff2575fc),
                            unselectedLabelColor: Colors.grey,
                            labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16),
                            tabs: [
                              Tab(text: "Giriş Yap"),
                              Tab(text: "Kayıt Ol"),
                            ],
                          ),
                          SizedBox(
                            height: 370,
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                // --- GİRİŞ YAP ---
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(height: 0),
                                    _buildTextField(
                                      controller: _loginUsernameController,
                                      hintText: "Kullanıcı Adı",
                                      icon: Icons.person_outline,
                                    ),
                                    const SizedBox(height: 16),
                                    _buildTextField(
                                      controller: _loginPasswordController,
                                      hintText: "Şifre",
                                      icon: Icons.lock_outline,
                                      obscureText: _loginObscure,
                                      showSuffix: true,
                                      isObscure: true,
                                      suffixIcon: AnimatedRotation(
                                        duration: const Duration(milliseconds: 260),
                                        turns: _loginEyeTurns,
                                        child: IconButton(
                                          icon: Icon(
                                            _loginObscure ? Icons.visibility_off : Icons.visibility,
                                            color: Colors.grey,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _loginObscure = !_loginObscure;
                                              _loginEyeTurns += 1;
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    _buildGradientButton(
                                      text: _loading ? "Giriş Yapılıyor..." : "Giriş Yap",
                                      onTap: _loading ? null : _loginWithUsername,
                                    ),
                                  ],
                                ),
                                // --- KAYIT OL ---
                                SingleChildScrollView(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.start,
                                    children: [
                                      SizedBox(height: 36),
                                      _buildTextField(
                                        controller: _registerUsernameController,
                                        hintText: "Kullanıcı Adı",
                                        icon: Icons.person_outline,
                                      ),
                                      const SizedBox(height: 16),
                                      _buildTextField(
                                        controller: _registerEmailController,
                                        hintText: "E-posta",
                                        icon: Icons.email_outlined,
                                      ),
                                      const SizedBox(height: 16),
                                      _buildTextField(
                                        controller: _registerPasswordController,
                                        hintText: "Şifre",
                                        icon: Icons.lock_outline,
                                        obscureText: _registerObscure,
                                        showSuffix: true,
                                        isObscure: true,
                                        suffixIcon: AnimatedRotation(
                                          duration: const Duration(milliseconds: 260),
                                          turns: _registerEyeTurns,
                                          child: IconButton(
                                            icon: Icon(
                                              _registerObscure ? Icons.visibility_off : Icons.visibility,
                                              color: Colors.grey,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _registerObscure = !_registerObscure;
                                                _registerEyeTurns += 1;
                                              });
                                            },
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 24),
                                      _buildGradientButton(
                                        text: _loading ? "Kayıt Olunuyor..." : "Kayıt Ol",
                                        onTap: _loading ? null : _registerUser,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool obscureText = false,
    bool showSuffix = false,
    bool isObscure = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      obscureText: isObscure ? obscureText : false,
      style: GoogleFonts.poppins(),
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: Colors.grey),
        hintText: hintText,
        hintStyle: GoogleFonts.poppins(color: Colors.grey.shade400),
        filled: true,
        fillColor: Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        suffixIcon: showSuffix ? suffixIcon : null,
      ),
    );
  }

  Widget _buildGradientButton({
    required String text,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [Color(0xff6a11cb), Color(0xff2575fc)],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
            ),
          ),
        ),
      ),
    );
  }

  // *** Kayıt Ol Fonksiyonu ***
  Future<void> _registerUser() async {
    setState(() {
      _errorMessage = null;
      _loading = true;
    });

    String username = _registerUsernameController.text.trim();
    String email = _registerEmailController.text.trim();
    String password = _registerPasswordController.text.trim();

    if (username.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = "Lütfen tüm alanları doldurun.";
        _loading = false;
      });
      return;
    }

    try {
      // Kullanıcı adının benzersiz olup olmadığını kontrol et
      final existing = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: username)
          .get();

      if (existing.docs.isNotEmpty) {
        setState(() {
          _errorMessage = "Bu kullanıcı adı zaten alınmış.";
          _loading = false;
        });
        return;
      }

      // Firebase Auth ile kullanıcı oluştur
      UserCredential userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);

      // Kullanıcı adını Firestore'da users koleksiyonuna kaydet
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set({
        'username': username,
        'email': email,
        'createdAt': FieldValue.serverTimestamp(),
      });

      setState(() {
        _errorMessage = "Kayıt başarılı! Artık giriş yapabilirsin.";
        _loading = false;
        // Giriş sekmesine geç
        _tabController.animateTo(0);
      });
    } on FirebaseAuthException catch (e) {
      setState(() {
        _errorMessage = e.message;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = "Bir hata oluştu: $e";
        _loading = false;
      });
    }
  }

  // *** Giriş Yap Fonksiyonu ***
  Future<void> _loginWithUsername() async {
    setState(() {
      _errorMessage = null;
      _loading = true;
    });

    String username = _loginUsernameController.text.trim();
    String password = _loginPasswordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = "Lütfen tüm alanları doldurun.";
        _loading = false;
      });
      return;
    }

    try {
      final userSnap = await FirebaseFirestore.instance
          .collection('users')
          .where('username', isEqualTo: username)
          .get();

      if (userSnap.docs.isEmpty) {
        setState(() {
          _errorMessage = "Böyle bir kullanıcı bulunamadı.";
          _loading = false;
        });
        return;
      }

      String email = userSnap.docs.first.data()['email'];
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);

      setState(() {
        _errorMessage = null;
        _loading = false;
      });

      // Giriş başarılı: Önce kilit ekranına yönlendir
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => LockScreen(
            onUnlock: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const ChatUserListScreen()),
              );
            },
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      setState(() {
        _errorMessage = e.message;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = "Bir hata oluştu: $e";
        _loading = false;
      });
    }
  }
}

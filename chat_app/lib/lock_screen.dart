import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlock; // PIN doğruysa çağrılır

  const LockScreen({Key? key, required this.onUnlock}) : super(key: key);

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pinController = TextEditingController();
  final _newPinController = TextEditingController();
  final _newPinRepeatController = TextEditingController();

  bool _loading = false;
  bool _showCreatePin = false;
  String? _error;
  String? _success;

  // Göz butonu için değişkenler
  bool _newPinObscure = true;
  bool _newPinRepeatObscure = true;
  bool _pinObscure = true;

  @override
  void initState() {
    super.initState();
    _checkIfPinExists();
  }

  Future<void> _checkIfPinExists() async {
    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = snap.data();
    if (data != null && data['lockPin'] != null && data['lockPin'].toString().isNotEmpty) {
      // PIN daha önce oluşturulmuş, doğrulama ekranı
      setState(() {
        _showCreatePin = false;
        _loading = false;
      });
    } else {
      // PIN yok, oluşturma ekranı
      setState(() {
        _showCreatePin = true;
        _loading = false;
      });
    }
  }

  Future<void> _checkPin() async {
    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = snap.data();
    final correctPin = data?['lockPin']?.toString();
    if (_pinController.text.trim() == correctPin) {
      setState(() {
        _success = "Başarıyla giriş yapıldı!";
        _loading = false;
      });
      await Future.delayed(const Duration(milliseconds: 400));
      widget.onUnlock(); // ChatUserListScreen açılacak
    } else {
      setState(() {
        _error = "Şifre yanlış!";
        _loading = false;
      });
    }
  }

  Future<void> _createPin() async {
    setState(() {
      _loading = true;
      _error = null;
      _success = null;
    });

    String pin = _newPinController.text.trim();
    String repeatPin = _newPinRepeatController.text.trim();

    if (pin.length < 4 || repeatPin.length < 4) {
      setState(() {
        _error = "PIN en az 4 haneli olmalı";
        _loading = false;
      });
      return;
    }

    if (pin != repeatPin) {
      setState(() {
        _error = "PIN'ler eşleşmiyor!";
        _loading = false;
      });
      return;
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    await FirebaseFirestore.instance.collection('users').doc(uid).update({'lockPin': pin});
    setState(() {
      _success = "PIN oluşturuldu! Lütfen tekrar giriş yap.";
      _showCreatePin = false;
      _loading = false;
      _newPinController.clear();
      _newPinRepeatController.clear();
    });
    await Future.delayed(const Duration(milliseconds: 800));
  }

  Widget _buildPinField({
    required TextEditingController controller,
    required String label,
    required bool obscureText,
    required VoidCallback onToggle,
  }) {
    return AnimatedContainer(
      duration: Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        obscureText: obscureText,
        maxLength: 8,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 18,
          letterSpacing: 2,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Color(0xff2575fc)),
          counterText: '',
          filled: true,
          fillColor: Color(0xfff3f6fc),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Color(0xff2575fc)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: Color(0xff6a11cb), width: 2),
          ),
          suffixIcon: IconButton(
            icon: AnimatedSwitcher(
              duration: Duration(milliseconds: 350),
              transitionBuilder: (child, anim) =>
                  RotationTransition(turns: child.key == ValueKey(true) ? anim : Tween<double>(begin: 0.5, end: 1).animate(anim), child: child),
              child: Icon(
                obscureText ? Icons.visibility_off : Icons.visibility,
                key: ValueKey(obscureText),
                color: Color(0xff2575fc),
                size: 26,
              ),
            ),
            onPressed: onToggle,
          ),
        ),
        onSubmitted: label.contains('Kodu') ? (_) => _checkPin() : null,
      ),
    );
  }

  Widget _buildGradientButton(String text, VoidCallback? onPressed) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff6a11cb), Color(0xff2575fc)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Color(0xff6a11cb).withOpacity(0.14),
            blurRadius: 10,
            offset: Offset(0, 6),
          )
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          foregroundColor: Colors.white,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 18,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }

  Widget _buildInfoBox(String text, Color color, [IconData? icon]) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 14),
      padding: EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.11),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Icon(icon, color: color, size: 20),
            ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w500, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Üst başlık & açıklama
                      Column(
                        children: [
                          ShaderMask(
                            shaderCallback: (Rect bounds) {
                              return LinearGradient(
                                colors: [Color(0xff6a11cb), Color(0xff2575fc)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ).createShader(bounds);
                            },
                            child: Icon(Icons.lock_outline, size: 70, color: Colors.white),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _showCreatePin ? "PIN Oluştur" : "Kilit Ekranı",
                            style: TextStyle(
                              fontSize: 29,
                              fontWeight: FontWeight.bold,
                              color: Color(0xff22306b),
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            _showCreatePin
                                ? "Mesajlara erişim için bir PIN belirle!"
                                : "Güvenlik için PIN kodunu gir.",
                            style: TextStyle(
                              fontSize: 16,
                              color: Color(0xff2575fc),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0xff2575fc).withOpacity(0.08),
                              blurRadius: 18,
                              offset: Offset(0, 9),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_error != null)
                              _buildInfoBox(_error!, Colors.red, Icons.error_outline),
                            if (_success != null)
                              _buildInfoBox(_success!, Colors.green, Icons.check_circle_outline),
                            if (_showCreatePin)
                              Column(
                                children: [
                                  _buildPinField(
                                    controller: _newPinController,
                                    label: "PIN",
                                    obscureText: _newPinObscure,
                                    onToggle: () {
                                      setState(() {
                                        _newPinObscure = !_newPinObscure;
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  _buildPinField(
                                    controller: _newPinRepeatController,
                                    label: "PIN Tekrar",
                                    obscureText: _newPinRepeatObscure,
                                    onToggle: () {
                                      setState(() {
                                        _newPinRepeatObscure = !_newPinRepeatObscure;
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 22),
                                  _buildGradientButton("PIN Oluştur", _loading ? null : _createPin),
                                ],
                              ),
                            if (!_showCreatePin)
                              Column(
                                children: [
                                  _buildPinField(
                                    controller: _pinController,
                                    label: "PIN Kodunu Gir",
                                    obscureText: _pinObscure,
                                    onToggle: () {
                                      setState(() {
                                        _pinObscure = !_pinObscure;
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 22),
                                  _buildGradientButton("Kilidi Aç", _loading ? null : _checkPin),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

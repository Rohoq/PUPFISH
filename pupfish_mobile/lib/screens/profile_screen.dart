import 'package:flutter/material.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Twój profil')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF17283F), Color(0xFF168A83)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Column(
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundColor: Color(0xFFE0F4EF),
                  child: Icon(
                    Icons.person_rounded,
                    size: 52,
                    color: Color(0xFF168A83),
                  ),
                ),
                SizedBox(height: 18),
                Text(
                  'Twoje miejsce w pupfish',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Gry, pasje i ludzie, z którymi je dzielisz.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFE1F6F1), height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    color: Color(0xFF168A83),
                    size: 30,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Profil już wkrótce',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF17283F),
                    ),
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Tutaj pojawią się informacje o Tobie i Twojej aktywności. Na razie to podgląd wyglądu profilu.',
                    style: TextStyle(color: Color(0xFF728092), height: 1.6),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

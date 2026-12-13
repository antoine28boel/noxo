import 'package:flutter/material.dart';

// Noxo's colours (see owl_painter.dart), for the TV.
const kTvAmber = Color(0xFFF2B53A);
const kTvCream = Color(0xFFF5E9D3);
const kTvNight = Color(0xFF120D09);
const kTvCard = Color(0xFF2A2018);
const kTvBark = Color(0xFF1E1610);

ThemeData noxoTvTheme() => ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: kTvAmber,
      useMaterial3: true,
      scaffoldBackgroundColor: kTvNight,
    );

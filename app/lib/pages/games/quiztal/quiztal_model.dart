import '/flutter_flow/flutter_flow_icon_button.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/flutter_flow/flutter_flow_widgets.dart';
import 'dart:ui';
import 'quiztal_widget.dart' show QuiztalWidget;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

class QuiztalModel extends FlutterFlowModel<QuiztalWidget> {
  ///  Local state fields for this page.

  int indicedeperguntaatual = 0;

  bool isAnswered = false;

  int? selectedOptions;

  int score = 0;

  bool isQuizOver = false;

  @override
  void initState(BuildContext context) {}

  @override
  void dispose() {}
}

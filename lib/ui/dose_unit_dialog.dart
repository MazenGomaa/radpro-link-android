import 'package:flutter/material.dart';

import '../model/models.dart';

Future<DoseUnit?> pickDoseUnit(BuildContext context, String title) =>
    showDialog<DoseUnit>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final u in DoseUnit.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(u),
              child: Text(u == DoseUnit.cpm ? 'cpm only' : u.label),
            ),
        ],
      ),
    );

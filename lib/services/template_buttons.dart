import '../models/whatsapp_models.dart';

/// Meta allows at most 10 buttons on a template, and of those only 2 can open
/// a link, 1 can call a number and 1 can copy an offer code.
const templateMaxButtons = 10;

const _perTypeLimit = {'URL': 2, 'PHONE_NUMBER': 1, 'COPY_CODE': 1};

/// An offer code on a copy button is at most 15 characters.
const copyCodeMaxLength = 15;

/// Which button types can still be added to this list, in the order they are
/// offered. Empty when the template is full.
List<String> buttonTypesAllowed(List<WaTemplateButton> current) {
  if (current.length >= templateMaxButtons) return const [];
  int count(String t) => current.where((b) => b.type == t).length;
  return [
    'QUICK_REPLY',
    for (final e in _perTypeLimit.entries)
      if (count(e.key) < e.value) e.key,
  ];
}

/// The words for each type, as shown in the add-a-button form.
String buttonTypeLabel(String type) => switch (type) {
  'URL' => 'Open a link',
  'PHONE_NUMBER' => 'Call a number',
  'COPY_CODE' => 'Copy an offer code',
  _ => 'Quick reply',
};

/// The buttons as the server wants them (`POST /templates`).
List<Map<String, String>> templateButtonsJson(List<WaTemplateButton> buttons) =>
    [
      for (final b in buttons)
        {
          'type': b.type,
          'text': b.text,
          if (b.type == 'URL') 'url': b.url,
          if (b.type == 'PHONE_NUMBER') 'phone_number': b.phone,
          if (b.type == 'COPY_CODE') 'example': b.example,
        },
    ];

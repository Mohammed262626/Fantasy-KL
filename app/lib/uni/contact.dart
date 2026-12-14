// Where managers reach the league admins, and the helpers that turn an action
// into a WhatsApp chat.

/// The admins' WhatsApp number in international form (no `+`, no leading
/// zeros) — what the `wa.me` link expects.
const String kUniAdminWhatsApp = '249967827496';

/// The same number the way it is shown to a person, e.g. on the login screen.
const String kUniAdminWhatsAppDisplay = '00249967827496';

/// A `wa.me` link that opens a chat with the admins, optionally pre-filled
/// with [text]. Opening happens on the device, so no bot token or secret ever
/// lives inside the app.
Uri uniWhatsAppUri({String? text}) => Uri.https(
      'wa.me',
      '/$kUniAdminWhatsApp',
      (text == null || text.isEmpty) ? null : {'text': text},
    );

/// "1 day" / "8 days" -- every "N days" the app shows (a 1-day Day Pass is
/// real since FR-F06b).
String dayCountLabel(int days) => days == 1 ? '1 day' : '$days days';

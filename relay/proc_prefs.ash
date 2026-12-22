// Unset KoLmafia preferences read as empty strings.
string procPref(string name, string fallback) {
	string value = get_property(name);
	return value == "" ? fallback : value;
}

boolean procOn() {
	return procPref("procRotate", "false").to_boolean();
}

// With one proclamation, the plain name supplies the second turn.
boolean procIncludesNone() {
	return procPref("procIncludeNone", "true").to_boolean();
}

// Public chat can be disabled independently of the existing chatbot hook.
boolean procPublicChat() {
	return procPref("procPublicChat", "true").to_boolean();
}

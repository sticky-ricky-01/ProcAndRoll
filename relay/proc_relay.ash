import <proc_prefs.ash>

// KoLmafia already sends these channels to chatbotScript. Share the list
// with the browser so it can discard them before making a local request.
string PROC_BOT_CHANNELS = "clan hobopolis slimetube dread hauntedhouse talkie";

boolean procRelayChannel(string channel) {
	return create_matcher("^[a-z][a-z0-9_-]*$", channel).find()
		&& !(" " + PROC_BOT_CHANNELS + " ").contains_text(" " + channel + " ");
}

boolean procNewMessage(string mid, string last) {
	// Public mids are increasing integers. Private and event IDs have prefixes.
	string numeric = "^[1-9][0-9]{0,17}$";
	if (!create_matcher(numeric, mid).find()) return false;
	return !create_matcher(numeric, last).find() || mid.to_int() > last.to_int();
}

string procChatPage(string page, string player, string pwd) {
	if (!create_matcher("^[1-9][0-9]*$", player).find()
		|| pwd == "" || page.contains_text("proc_public_chat.js")) return page;
	matcher head = create_matcher("(?i)<head\\b[^>]*>|(?=<(?:body|script)\\b)", page);
	if (!head.find()) return page;
	string script = "<script src=\"/proc_public_chat.js\" data-player=\"" + player
		+ "\" data-pwd=\"" + pwd.entity_encode() + "\" data-skip=\"" + PROC_BOT_CHANNELS
		+ "\"></script>";
	return page.substring(0, head.end()) + script + page.substring(head.end());
}

void procChatRelay() {
	if (get_path() != "mchat.php" && get_path() != "lchat.php") return;
	// Returning without writing lets KoLmafia serve the page normally.
	if (!procOn() || !procPublicChat()) return;
	write(procChatPage(visit_url(), my_id(), my_hash()));
}

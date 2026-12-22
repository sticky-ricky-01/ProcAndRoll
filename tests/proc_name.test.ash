// Run logged out with 'call tests/proc_name.test.ash'. These fixtures are
// handwritten. Never paste a character sheet here, it contains session data.
import <proc_name.ash>
import <proc_relay.ash>

int failures = 0;
int cases = 0;

void check(string what, string got, string want) {
	cases += 1;
	if (got != want) {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
		failures += 1;
	}
}

void checkInt(string what, int got, int want) {
	check(what, got.to_string(), want.to_string());
}

void checkBool(string what, boolean got, boolean want) {
	check(what, got.to_string(), want.to_string());
}

string radio(int which, string extra) {
	return "<tr><td valign=middle><input type=\"radio\" name=\"whichcgi\" value=\""
		+ which + "\" id=\"ncgi" + which + "\"" + extra + "></td><td>";
}

string noneRow(string extra) {
	return radio(0, extra)
		+ "<label for=\"ncgi0\"><b>Testwright</b><br>"
		+ "<small style=\"color: gray\">None</small></label></td></tr>";
}

string realRow(int which, string name, string blurb, string extra) {
	return radio(which, extra)
		+ "<label for=\"ncgi" + which + "\"><b><style>\n"
		+ "@keyframes ncgi" + which + "pulse { 0%,100% { color: var(--base); } }\n"
		+ ".ncgi" + which + "c { position: relative; display: inline-block; }\n"
		+ "</style><span class=\"ncgi" + which + "\">"
		+ "<i style=\"left:2%\"></i><span class=\"ncgi" + which + "t\">Testwright</span>"
		+ "</span></b><br><small><b>" + name + "</b>: " + blurb
		+ "</small></label></td></tr>";
}

string popup(string rows) {
	return "<div><form method=\"post\" action=\"charsheet.php\">"
		+ "<input type=\"hidden\" name=\"action\" value=\"namecgi\">"
		+ "<table cellpadding=4 cellspacing=0>" + rows + "</table>"
		+ "<center><input class=button type=\"submit\" value=\"Activate\"></center>"
		+ "</form></div>";
}

string oneProclamation() {
	return popup(noneRow("") + realRow(1, "Fiery", "This name is on fire.", " checked"));
}

string threeOwned() {
	return popup(noneRow(" checked")
		+ realRow(1, "Fiery", "This name is on fire.", "")
		+ realRow(4, "Frosty", "This name is chilly.", "")
		+ realRow(9, "Regal", "This name has airs.", ""));
}

proc_name [int] listOf(string spec) {
	proc_name [int] out;
	foreach i, part in spec.split_string(",") {
		if (part == "") continue;
		int at = part.index_of(":");
		proc_name row;
		row.which = part.substring(0, at).to_int();
		row.name = part.substring(at + 1);
		out[count(out)] = row;
	}
	return out;
}

string whichesOf(proc_name [int] rows) {
	buffer out;
	foreach i, row in rows {
		if (out.length() > 0) out.append(",");
		out.append(row.which.to_string());
	}
	return out.to_string();
}

void checkSheet() {
	proc_name [int] got = procParse(oneProclamation());
	checkInt("a sheet with one proclamation reads two rows", count(got), 2);
	checkInt("None first, numbered zero", got[0].which, 0);
	check("and with no name, which is how None is known", got[0].name, "");
	checkBool("and not active", got[0].active, false);
	checkInt("then the proclamation, at its own id", got[1].which, 1);
	check("named", got[1].name, "Fiery");
	check("with its blurb", got[1].blurb, "This name is on fire.");
	checkBool("and active, from the checked radio", got[1].active, true);

	got = procParse(threeOwned());
	checkInt("three owned reads four rows", count(got), 4);
	check("in the page's order, which is ascending", whichesOf(got), "0,1,4,9");
	check("each name with its own row", got[1].name + "/" + got[2].name + "/" + got[3].name,
		"Fiery/Frosty/Regal");
	check("and the blurbs likewise", got[3].blurb, "This name has airs.");
	checkBool("None is the one checked here", got[0].active, true);
	checkBool("and the first real one is not", got[1].active, false);

	checkInt("an empty page reads as no list", count(procParse("")), 0);
	checkInt("and so does a page with no popup in it",
		count(procParse("<html><body>Nothing to see</body></html>")), 0);

	string reordered = "<tr><td><input checked='checked' id='ncgi8'\n"
		+ "value='8' name='whichcgi' type='radio'></td><td>"
		+ "<label for='ncgi8'><small><b>Ice &amp; Fire</b>: Cool.</small></label></td></tr>";
	got = procParse(popup(reordered + noneRow(" data-checked='1'")));
	check("attribute order and quoting do not matter", whichesOf(got), "8,0");
	check("labels decode once", got[0].name, "Ice & Fire");
	checkInt("only the checked attribute counts", procActive(got).which, 8);

	string broken = radio(2, "") + "<small>?</small></td></tr>";
	checkInt("a missing label cannot borrow the next one or count as None",
		count(procParse(popup(noneRow(" checked") + broken + realRow(4, "Frosty", "", "")))), 0);
	checkInt("no checked row", count(procParse(popup(noneRow("")))), 0);
	checkInt("two checked rows", count(procParse(popup(reordered + noneRow(" checked")))), 0);
	checkInt("duplicate IDs", count(procParse(popup(noneRow(" checked") + noneRow("")))), 0);
	checkInt("a malformed ID invalidates the whole sheet",
		count(procParse(oneProclamation().replace_string("value=\"0\"", "value=\"?\""))), 0);
	string separate = "<input type=radio name=whichcgi value=5 id=ncgi5 checked>"
		+ "<input type=radio name=whichcgi value=2 id=ncgi2>"
		+ "<label for=ncgi2><small>None</small></label>"
		+ "<label for=ncgi5><small><b>Fiery</b>: Warm.</small></label>";
	got = procParse(separate);
	check("radio order survives reversed labels", whichesOf(got), "5,2");
	check("name follows its ID outside a table", got[0].name, "Fiery");
	checkInt("mismatched label", count(procParse(separate.replace_string("for=ncgi5", "for=ncgi6"))), 0);
	checkInt("unmatched label", count(procParse(separate + "<label for=ncgi8>?</label>")), 0);
}

void checkReceipt() {
	proc_switch result = procReceipt(procParse(oneProclamation()), 1);
	checkBool("confirmed switch", result.ok, true);
	check("confirmed name", result.name, "Fiery");
	result = procReceipt(procParse(threeOwned()), 4);
	checkBool("KoL kept another selection", result.ok, false);
	checkInt("report the selection KoL kept", result.which, 0);
	checkBool("no receipt", procReceipt(procParse(""), 0).ok, false);
}

void checkCycle() {
	proc_name [int] owned = listOf("0:,1:Fiery,4:Frosty");
	check("with None in, every row is a turn",
		whichesOf(procEligible(owned, true)), "0,1,4");
	check("with None out, only the real ones",
		whichesOf(procEligible(owned, false)), "1,4");

	proc_name [int] one = listOf("0:,1:Fiery");
	check("one owned, None in, is a cycle of two",
		whichesOf(procEligible(one, true)), "0,1");
	check("one owned, None out, is a cycle of one",
		whichesOf(procEligible(one, false)), "1");

	proc_name [int] cycle = procEligible(owned, true);
	checkInt("from None it goes to the first proclamation",
		procStep(cycle, "0"), 1);
	checkInt("then on to the next", procStep(cycle, "1"), 4);
	checkInt("and wraps back to None", procStep(cycle, "4"), 0);

	checkInt("an unset position starts at the top", procStep(cycle, ""), 0);
	checkInt("so does one naming something not in the cycle",
		procStep(cycle, "7"), 0);
	checkInt("and one that is not a number", procStep(cycle, "Fiery"), 0);

	checkInt("a cycle of one has no next",
		procStep(procEligible(one, false), "1"), -1);
	checkInt("and neither has a cycle of none",
		procStep(procEligible(listOf(""), true), ""), -1);
	checkInt("first step skips the active plain name", procStep(procParse(threeOwned())), 1);
	checkInt("first step wraps from an active proclamation", procStep(procParse(oneProclamation())), 0);
	checkInt("excluding the active plain name starts at the first decoration",
		procStep(procEligible(procParse(threeOwned()), false)), 1);
	check("None is identified by its label, independent of ID",
		whichesOf(procEligible(listOf("7:,0:Fiery,2:Regal"), false)), "0,2");
}

void checkCache() {
	string packed = procPack(procParse(threeOwned()));
	check("the list packs to one field", packed, "0:|1:Fiery|4:Frosty|9:Regal");
	proc_name [int] back = procUnpack(packed);
	checkInt("and comes back whole", count(back), 4);
	check("with the numbers intact", whichesOf(back), "0,1,4,9");
	check("and the names", back[1].name + "/" + back[3].name, "Fiery/Regal");

	checkInt("a packed list with a bad number reads as nothing",
		count(procUnpack("0:|x:Fiery|4:Frosty")), 0);
	checkInt("an empty field likewise", count(procUnpack("")), 0);
	checkInt("missing colon", count(procUnpack("0:|broken|4:Frosty")), 0);
	checkInt("empty entry", count(procUnpack("0:||4:Frosty")), 0);
	checkInt("trailing separator", count(procUnpack("0:|4:Frosty|")), 0);
	checkInt("negative ID", count(procUnpack("0:|-1:Fiery")), 0);
	checkInt("duplicate ID", count(procUnpack("0:|0:Fiery")), 0);
	checkInt("missing position forces a refresh", count(procRestore(packed, "")), 0);
	checkInt("stale position forces a refresh", count(procRestore(packed, "7")), 0);
	checkInt("cached position is active", procActive(procRestore(packed, "4")).which, 4);
	checkInt("next step from the cache", procStep(procRestore(packed, "4")), 9);
	back[1].name = "A|B:%7C";
	check("cache delimiters in names round-trip", procUnpack(procPack(back))[1].name, "A|B:%7C");
}

void checkSender() {
	check("a plain name is left alone", procPlain("Testwright"), "Testwright");
	check("a decorated one comes back whole",
		procPlain("<span data-pname=\"Testwright\"><span class=\"ncgi1c\">T<i></i>"
			+ "</span>estwright</span>"),
		"Testwright");

	check("and without data-pname the tags simply come off",
		procPlain("<b><span class=\"ncgi1c\">T<i></i></span>estwright</b>"),
		"Testwright");
	check("a name with no markup and no angle bracket is untouched",
		procPlain("Testwright Two"), "Testwright Two");
	check("and nothing is still nothing", procPlain(""), "");
	checkBool("sender matches without case", procIsSelf("TESTwright", "Testwright"), true);
	checkBool("the explicit name wins over decorated text",
		procIsSelf("<span data-pname='Testwright Two'>Noise</span>", "Testwright Two"), true);
	checkBool("another sender cannot rotate", procIsSelf("Someone Else", "Testwright"), false);
	checkBool("empty sender and player cannot match", procIsSelf("", ""), false);
}

void checkRelay() {
	foreach i, channel in split_string("games radio newbie trade normal", " ") {
		checkBool("relay handles /" + channel, procRelayChannel(channel), true);
	}
	foreach i, channel in split_string("clan hobopolis slimetube dread hauntedhouse talkie", " ") {
		checkBool("chatbot handles /" + channel, procRelayChannel(channel), false);
	}
	checkBool("unknown destination", procRelayChannel(""), false);
	checkBool("malformed channel", procRelayChannel("games/test"), false);
	checkBool("first public message", procNewMessage("19", ""), true);
	checkBool("new public message", procNewMessage("100", "99"), true);
	checkBool("replayed message", procNewMessage("20", "20"), false);
	checkBool("older message", procNewMessage("19", "20"), false);
	checkBool("private message", procNewMessage("pm123_1", ""), false);
	checkBool("no message ID", procNewMessage("", ""), false);
	checkBool("invalid position can recover", procNewMessage("21", "broken"), true);

	string page = "<HTML><HEAD><script>start()</script></HEAD></HTML>";
	string injected = procChatPage(page, "123", "fixture");
	checkBool("hook loads before the game script", injected.starts_with(
		"<HTML><HEAD><script src=\"/proc_public_chat.js\""), true);
	check("only one hook per page", procChatPage(injected, "123", "fixture"), injected);
	check("logged out", procChatPage(page, "0", ""), page);
	check("no session", procChatPage(page, "123", ""), page);
	check("leave errors alone", procChatPage("unavailable", "123", "fixture"), "unavailable");
}

void main() {
	checkSheet();
	checkReceipt();
	checkCycle();
	checkCache();
	checkSender();
	checkRelay();
	if (failures > 0) abort("proc_name: " + failures + " failure(s)");
	print("proc_name: all cases passed (" + cases + ")", "green");
}

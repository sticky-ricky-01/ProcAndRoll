// The CLI and both chat adapters use the same rotation.
import <proc_prefs.ash>

record proc_name {
	int which;       // KoL's whichcgi ID, independent of display order
	string name;     // empty only for the plain name
	string blurb;
	boolean active;
};

record proc_switch {
	boolean ok;
	string why;
	int which;
	string name;
};

string PROC_LIST_PREF = "_procList";
string PROC_LAST_PREF = "_procLast";

// KoL links each radio to its label by ID. Follow that link, independent of
// the table layout, attribute order or markup used to decorate the name.
proc_name [int] procParse(string page) {
	proc_name [int] rows;
	proc_name [int] invalid;
	if (!page.contains_text("whichcgi")) return invalid;

	string [string] labels;
	foreach i, html in xpath(page, "//label[@for]") {
		matcher link = create_matcher("^<label\\b[^>]* for=\"ncgi([0-9]+)\"", html);
		if (!link.find()) continue;
		string key = link.group(1);
		if (labels contains key) return invalid;
		labels[key] = html;
	}

	int checked = 0;
	foreach i, tag in xpath(page, "//input[@name='whichcgi']") {
		matcher value = create_matcher(" value=\"([0-9]+)\"", tag);
		if (!tag.contains_text(" type=\"radio\"") || !value.find()) return invalid;
		string key = value.group(1);
		if (!tag.contains_text(" id=\"ncgi" + key + "\"") || !(labels contains key)) return invalid;
		string label = labels[key];
		remove labels[key];

		proc_name row;
		row.which = key.to_int();
		if (row.which.to_string() != key) return invalid;
		row.active = tag.contains_text(" checked=");
		if (row.active) checked += 1;

		matcher named = create_matcher(
			"<small[^>]*>\\s*<b>([^<]+)</b>\\s*:\\s*([^<]*)</small>", label);
		if (named.find()) {
			row.name = named.group(1).entity_decode();
			row.blurb = named.group(2).entity_decode();
			if (row.name == "") return invalid;
		} else if (!create_matcher("<small[^>]*>\\s*None\\s*</small>", label).find()) {
			// A broken label must never silently become the plain name.
			return invalid;
		}
		rows[count(rows)] = row;
	}
	if (checked != 1 || count(labels) > 0) return invalid;
	return rows;
}

// Keep the daily which:name|which:name format. The CLI fetches blurbs fresh.
string procPack(proc_name [int] rows) {
	buffer packed;
	foreach i, row in rows {
		if (packed.length() > 0) packed.append("|");
		string name = row.name.replace_string("%", "%25").replace_string("|", "%7C");
		packed.append(row.which + ":" + name);
	}
	return packed.to_string();
}

proc_name [int] procUnpack(string packed) {
	proc_name [int] rows;
	proc_name [int] invalid;
	boolean [int] seen;
	// split_string discards trailing empty fields.
	if (packed == "" || packed.ends_with("|")) return invalid;
	foreach i, part in packed.split_string("\\|") {
		matcher entry = create_matcher("^([0-9]+):(.*)$", part);
		if (!entry.find()) return invalid;
		proc_name row;
		row.which = entry.group(1).to_int();
		if (seen[row.which] || row.which.to_string() != entry.group(1)) return invalid;
		seen[row.which] = true;
		row.name = entry.group(2).replace_string("%7C", "|").replace_string("%25", "%");
		rows[i] = row;
	}
	return rows;
}

// Old installs may have a catalogue but no cursor. Fetch once in that case.
proc_name [int] procRestore(string packed, string last) {
	proc_name [int] rows = procUnpack(packed);
	foreach i, row in rows {
		if (row.which.to_string() == last) {
			rows[i].active = true;
			return rows;
		}
	}
	clear(rows);
	return rows;
}

proc_name procActive(proc_name [int] rows) {
	foreach i, row in rows {
		if (row.active) return row;
	}
	return new proc_name(-1);
}

proc_name [int] procEligible(proc_name [int] owned, boolean none) {
	proc_name [int] cycle;
	foreach i, row in owned {
		if (none || row.name != "") cycle[count(cycle)] = row;
	}
	return cycle;
}

int procStep(proc_name [int] cycle, string last) {
	if (count(cycle) < 2) return -1;
	foreach i, row in cycle {
		if (row.which.to_string() == last) return cycle[(i + 1) % count(cycle)].which;
	}
	// The previous selection may have been excluded by procIncludeNone.
	return cycle[0].which;
}

int procStep(proc_name [int] cycle) {
	return procStep(cycle, procActive(cycle).which.to_string());
}

// Only a checked radio confirms the switch. A successful HTTP request alone
// doesn't tell us whether KoL accepted the selection.
proc_switch procReceipt(proc_name [int] rows, int which) {
	proc_name current = procActive(rows);
	if (current.which < 0) return new proc_switch(false, "could not read the proclamation list back", -1);
	if (current.which == which) return new proc_switch(true, "", which, current.name);
	return new proc_switch(false, "asked for " + which + ", KoL kept " + current.which,
		current.which, current.name);
}

void procForget() {
	set_property(PROC_LIST_PREF, "");
}

// A fresh sheet supplies both the catalogue and the starting position.
void procRemember(proc_name [int] rows) {
	if (count(rows) == 0) {
		procForget();
		return;
	}
	set_property(PROC_LIST_PREF, procPack(rows));
	set_property(PROC_LAST_PREF, procActive(rows).which.to_string());
}

proc_name [int] procFetch() {
	return procParse(visit_url("charsheet.php", false));
}

proc_name [int] procRefresh() {
	proc_name [int] rows = procFetch();
	procRemember(rows);
	return rows;
}

proc_name [int] procOwned() {
	proc_name [int] rows = procRestore(get_property(PROC_LIST_PREF), get_property(PROC_LAST_PREF));
	if (count(rows) > 0) return rows;
	return procRefresh();
}

proc_name [int] procCycle() {
	return procEligible(procOwned(), procIncludesNone());
}

// Status panels may poll this. Never fetch a sheet just to draw a count.
int procTurnsCached() {
	proc_name [int] rows = procUnpack(get_property(PROC_LIST_PREF));
	if (count(rows) == 0) return -1;
	return count(procEligible(rows, procIncludesNone()));
}

proc_switch procSet(int which) {
	string page = visit_url("charsheet.php?action=namecgi&whichcgi=" + which
		+ "&pwd=" + my_hash(), true);
	proc_name [int] rows = procParse(page);
	proc_switch result = procReceipt(rows, which);
	if (result.ok) procRemember(rows);
	else {
		// Never retry a POST on this line. Read the actual selection next time.
		procForget();
		if (page == "") result.why = "KoL said nothing back";
	}
	return result;
}

int procNextWhich() {
	return procStep(procCycle());
}

proc_switch procNext() {
	proc_name [int] owned = procOwned();
	if (count(owned) == 0) return new proc_switch(false, "could not read the proclamation list", -1);
	int next = procStep(procEligible(owned, procIncludesNone()));
	if (next < 0) return new proc_switch(false, "nothing to rotate between", -1);
	return procSet(next);
}

// Decorations can split a name between letters. Prefer KoL's intact name.
string procPlain(string sender) {
	if (!sender.contains_text("<")) return sender;
	matcher named = create_matcher("(?i)\\sdata-pname\\s*=\\s*([\"'])(.*?)\\1", sender);
	if (named.find()) return named.group(2);
	return create_matcher("<[^>]*>", sender).replace_all("");
}

boolean procIsSelf(string sender, string player) {
	return player != "" && procPlain(sender).to_lower_case() == player.to_lower_case();
}

// Chat reports a line after it was sent. Failures stay quiet here. Use
// 'proc next' in the CLI to see the reason a switch didn't take.
void procTurn(string sender) {
	if (!procOn() || !procIsSelf(sender, my_name())) return;
	procNext();
}

import <proc_name.ash>

void procCliStatus(proc_name [int] owned) {
	boolean enabled = procOn();
	string status = "proc: rotation is " + (enabled ? "ON" : "off");
	if (count(owned) == 0) {
		print(status + ", but the proclamation list was unreadable. Are you logged in?", "red");
		return;
	}
	boolean includeNone = procIncludesNone();
	int turns = count(procEligible(owned, includeNone));
	print(status + ", the plain name is " + (includeNone ? "in" : "out")
		+ ", " + turns + (turns == 1 ? " turn" : " turns"),
		enabled && turns < 2 ? "red" : "olive");
	if (enabled && turns < 2) {
		print("proc: nothing to rotate between -- "
			+ (includeNone ? "you need another proclamation" : "try set procIncludeNone = true"), "red");
	}
}

void procCliList() {
	proc_name [int] owned = procRefresh();
	foreach i, row in owned {
		print("  " + row.which + "  " + (row.name == "" ? "(the plain name)" : row.name)
			+ (row.blurb == "" ? "" : " -- " + row.blurb)
			+ (row.active ? "   <-- active" : ""),
			row.active ? "green" : "black");
	}
	procCliStatus(owned);
}

void procCliNext() {
	proc_switch result = procNext();
	if (!result.ok) {
		print("proc: " + result.why, "red");
		return;
	}
	print("proc: now wearing " + (result.name == "" ? "the plain name" : result.name)
		+ " (" + result.which + ")", "green");
}

// Varargs let a bare 'proc' list the sheet without prompting for an argument.
void main(string ... words) {
	string command = count(words) > 0 ? words[0].to_lower_case() : "";
	switch (command) {
	case "":
		procCliList();
		return;
	case "next":
		procCliNext();
		return;
	case "on":
		set_property("procRotate", "true");
		procCliStatus(procRefresh());
		if (procPublicChat()) print("proc: open or reload relay chat for public channels.", "olive");
		return;
	case "off":
		set_property("procRotate", "false");
		print("proc: rotation is off", "olive");
		return;
	}
	print("proc: try 'proc', 'proc next', 'proc on' or 'proc off'.", "red");
}

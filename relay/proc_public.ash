// Local relay callback. Only a current session can request a rotation.
import <proc_relay.ash>
import <proc_name.ash>

void main() {
	if (!procOn() || !procPublicChat() || my_hash() == "" || form_field("pwd") != my_hash()
		|| my_id().to_int() <= 0 || form_field("player") != my_id()
		|| !procRelayChannel(form_field("channel"))) {
		write("ignored");
		return;
	}

	string mid = form_field("mid");
	// Classic confirmations have no message ID. They are handled only on send.
	if (mid != "classic") {
		if (!procNewMessage(mid, get_property("_procPublicMid"))) {
			write("ignored");
			return;
		}
		// Mark before switching. A later poll must never retry a failed POST.
		set_property("_procPublicMid", mid);
	}
	proc_switch result = procNext();
	write(result.ok ? "rotated" : "unchanged");
}

// A host can pass just the sender. Varargs avoid a prompt when it's missing.
import <proc_name.ash>

void main(string ... words) {
	if (count(words) > 0) procTurn(words[0]);
}

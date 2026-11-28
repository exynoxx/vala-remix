int calls;

string make (string s) {
	calls++;
	return s;
}

class Foo {
	public string? field;
	public int sets;
	string? _prop;
	public string? prop {
		get { return _prop; }
		set { sets++; _prop = value; }
	}
}

void main () {
	string? s = null;
	s ??= make ("a");
	assert (s == "a" && calls == 1);
	s ??= make ("b");
	assert (s == "a" && calls == 1);

	int? n = null;
	n ??= 5;
	n ??= 6;
	assert (n == 5);

	var foo = new Foo ();
	foo.field ??= "f";
	foo.field ??= "g";
	assert (foo.field == "f");

	foo.prop ??= "p";
	foo.prop ??= "q";
	assert (foo.prop == "p" && foo.sets == 1);

	if (true)
		s ??= "x";
}

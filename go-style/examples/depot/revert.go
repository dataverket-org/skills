package depot

// reverter collects undo steps and runs them, newest first, unless the
// setup succeeded. It keeps a constructor from leaving half its work behind.
type reverter struct {
	undo []func()
}

func (r *reverter) add(fn func()) {
	r.undo = append(r.undo, fn)
}

// fail is always deferred.
func (r *reverter) fail() {
	for i := len(r.undo) - 1; i >= 0; i-- {
		r.undo[i]()
	}
}

// success is called once, on the line before the final return.
func (r *reverter) success() {
	r.undo = nil
}

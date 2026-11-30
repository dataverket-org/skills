package depot

import (
	"fmt"
	"strings"
)

// Options is plain data, exported so every knob is visible in one place.
type Options struct {
	// QueueGroup lets several depots share the commands.
	QueueGroup string
	// OnError receives every error the depot cannot return to anyone.
	OnError func(error)
}

// Option can fail: a bad value is refused where it is set, with a class
// the caller can check, instead of surfacing later as odd behaviour.
type Option func(*Options) error

// QueueGroup sets the queue group name.
func QueueGroup(name string) Option {
	return func(o *Options) error {
		if name == "" || strings.ContainsAny(name, " .*>") {
			return fmt.Errorf("%w: queue group must be a single subject token", ErrBadRequest)
		}

		o.QueueGroup = name

		return nil
	}
}

// OnError sets the error callback.
func OnError(fn func(error)) Option {
	return func(o *Options) error {
		o.OnError = fn

		return nil
	}
}

// processOptions applies the options, then the defaults.
func processOptions(opts ...Option) (*Options, error) {
	options := &Options{QueueGroup: "depot-commands", OnError: func(error) {}}

	for _, opt := range opts {
		err := opt(options)
		if err != nil {
			return nil, err
		}
	}

	return options, nil
}

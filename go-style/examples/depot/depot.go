// Package depot is the MallBots depot: it turns an order into a shopping
// list a bot can follow. It takes commands over NATS request/reply.
//
// The book runs commands over JetStream with a saga behind them. This
// example keeps the subjects and the domain and drops the rest.
package depot

import (
	"encoding/json"
	"errors"
	"fmt"
	"sync"

	"github.com/nats-io/nats.go"
)

// Command subjects.
const (
	SubjectCreate = "mallbots.depot.commands.CreateShoppingList"
	SubjectCancel = "mallbots.depot.commands.CancelShoppingList"
)

// CreateShoppingList asks for a list for an order.
type CreateShoppingList struct {
	ID    ShoppingListID `json:"id"`
	Order OrderID        `json:"order_id"`
	Items []OrderItem    `json:"items"`
}

// CancelShoppingList asks for a list to be dropped.
type CancelShoppingList struct {
	ID ShoppingListID `json:"id"`
}

// Reply answers every command. Code is empty on success.
type Reply struct {
	Stops   []Stop `json:"stops,omitempty"`
	Code    string `json:"code,omitempty"`
	Message string `json:"message,omitempty"`
}

// errorCode pairs a code on the wire with the error class it stands for.
type errorCode struct {
	code  string
	class error
}

// errorCodes is how an error class crosses the wire. Policy is a table:
// a new class is one line, and both directions read the same rows. It is a
// function, so nothing can write to it.
func errorCodes() []errorCode {
	return []errorCode{
		{"bad_request", ErrBadRequest},
		{"not_found", ErrNotFound},
	}
}

// Depot holds its options, its lists and the subscriptions it created.
type Depot struct {
	opts *Options
	subs []*nats.Subscription

	mu    sync.Mutex
	lists map[ShoppingListID]*ShoppingList
}

// New starts a depot on a connection the caller already owns.
func New(nc *nats.Conn, opts ...Option) (*Depot, error) {
	options, err := processOptions(opts...)
	if err != nil {
		return nil, err
	}

	d := &Depot{opts: options, lists: map[ShoppingListID]*ShoppingList{}}

	revert := &reverter{}
	defer revert.fail()

	// Subscribe to each command. A failure undoes the ones before it.
	commands := []struct {
		subject string
		decide  func([]byte) (Reply, error)
	}{
		{SubjectCreate, d.create},
		{SubjectCancel, d.cancel},
	}

	for _, cmd := range commands {
		sub, err := nc.QueueSubscribe(cmd.subject, options.QueueGroup, d.serve(cmd.decide))
		if err != nil {
			return nil, fmt.Errorf("subscribe %q: %w", cmd.subject, err)
		}

		revert.add(func() { _ = sub.Unsubscribe() })
		d.subs = append(d.subs, sub)
	}

	// Wait until the server knows about the subscriptions, so a depot that
	// New returned is one that answers.
	err = nc.Flush()
	if err != nil {
		return nil, fmt.Errorf("flush subscriptions: %w", err)
	}

	revert.success()

	return d, nil
}

// Stop removes what New created. The connection was passed in, so it stays
// open: whoever creates a resource closes it.
func (d *Depot) Stop() error {
	var errs []error
	for _, sub := range d.subs {
		errs = append(errs, sub.Unsubscribe())
	}

	return errors.Join(errs...)
}

// create decides what a CreateShoppingList command does. No NATS in here.
func (d *Depot) create(data []byte) (Reply, error) {
	var cmd CreateShoppingList

	err := json.Unmarshal(data, &cmd)
	if err != nil {
		return Reply{}, fmt.Errorf("%w: %w", ErrBadRequest, err)
	}

	if cmd.ID == "" || cmd.Order == "" {
		return Reply{}, ErrIDBlank
	}

	d.mu.Lock()
	defer d.mu.Unlock()

	// Commands can be delivered twice. The second one gets the first answer.
	existing, ok := d.lists[cmd.ID]
	if ok {
		return Reply{Stops: existing.Stops}, nil
	}

	stops, err := planStops(cmd.Items)
	if err != nil {
		return Reply{}, err
	}

	d.lists[cmd.ID] = &ShoppingList{ID: cmd.ID, Order: cmd.Order, Stops: stops}

	return Reply{Stops: stops}, nil
}

// cancel decides what a CancelShoppingList command does.
func (d *Depot) cancel(data []byte) (Reply, error) {
	var cmd CancelShoppingList

	err := json.Unmarshal(data, &cmd)
	if err != nil {
		return Reply{}, fmt.Errorf("%w: %w", ErrBadRequest, err)
	}

	d.mu.Lock()
	defer d.mu.Unlock()

	list, ok := d.lists[cmd.ID]
	if !ok {
		return Reply{}, fmt.Errorf("%w: shopping list %q", ErrNotFound, cmd.ID)
	}

	return Reply{}, list.Cancel()
}

// errorReply decides what a client is told about an error. Known classes
// keep their message. Anything else is internal and its text stays here.
func errorReply(err error) Reply {
	for _, row := range errorCodes() {
		if errors.Is(err, row.class) {
			return Reply{Code: row.code, Message: err.Error()}
		}
	}

	return Reply{Code: "internal", Message: ErrInternal.Error()}
}

// replyError is the client's side of the same table.
func replyError(reply Reply) error {
	if reply.Code == "" {
		return nil
	}

	for _, row := range errorCodes() {
		if reply.Code == row.code {
			return fmt.Errorf("%w: %s", row.class, reply.Message)
		}
	}

	return fmt.Errorf("%w: %s", ErrInternal, reply.Message)
}

// serve is wiring: bytes in, decide, bytes out.
func (d *Depot) serve(decide func([]byte) (Reply, error)) nats.MsgHandler {
	return func(msg *nats.Msg) {
		reply, err := decide(msg.Data)
		if err != nil {
			d.opts.OnError(err)
			reply = errorReply(err)
		}

		data, err := json.Marshal(reply)
		if err != nil {
			d.opts.OnError(err)

			return
		}

		err = msg.Respond(data)
		if err != nil {
			d.opts.OnError(fmt.Errorf("respond on %q: %w", msg.Subject, err))
		}
	}
}

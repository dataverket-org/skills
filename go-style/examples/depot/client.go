package depot

import (
	"encoding/json"
	"fmt"
	"time"

	"github.com/nats-io/nats.go"
)

// Client is what other modules use to command the depot. Every method has
// the same shape: call run, wrap the error with what was attempted. Callers
// never build a subject or a payload by hand.
//
// These methods get no unit tests. They hold no decision of ours: the
// subjects and field names are checked by the real depot in the
// end-to-end test.
type Client struct {
	nc      *nats.Conn
	timeout time.Duration
}

// NewClient returns a client on a connection the caller owns.
func NewClient(nc *nats.Conn) *Client {
	return &Client{nc: nc, timeout: 2 * time.Second}
}

// CreateShoppingList asks the depot to plan a list and returns its stops.
func (c *Client) CreateShoppingList(cmd CreateShoppingList) ([]Stop, error) {
	reply, err := c.run(SubjectCreate, cmd)
	if err != nil {
		return nil, fmt.Errorf("create shopping list %q: %w", cmd.ID, err)
	}

	return reply.Stops, nil
}

// CancelShoppingList asks the depot to drop a list.
func (c *Client) CancelShoppingList(id ShoppingListID) error {
	_, err := c.run(SubjectCancel, CancelShoppingList{ID: id})
	if err != nil {
		return fmt.Errorf("cancel shopping list %q: %w", id, err)
	}

	return nil
}

func (c *Client) run(subject string, cmd any) (Reply, error) {
	data, err := json.Marshal(cmd)
	if err != nil {
		return Reply{}, err
	}

	msg, err := c.nc.Request(subject, data, c.timeout)
	if err != nil {
		return Reply{}, err
	}

	var reply Reply

	err = json.Unmarshal(msg.Data, &reply)
	if err != nil {
		return Reply{}, err
	}

	return reply, replyError(reply)
}

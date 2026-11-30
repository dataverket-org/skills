package depot

import (
	"errors"
	"reflect"
	"testing"
)

// Unit tests cover the depot's own decisions. There is no NATS here:
// delivery and queue groups belong to NATS, encoding to encoding/json.

func TestPlanStops(t *testing.T) {
	tests := []struct {
		name  string
		items []OrderItem
		want  []Stop
		err   error
	}{{
		name: "one stop per store, in a stable order",
		items: []OrderItem{
			{Store: "toys", Product: "wizard", Quantity: 1},
			{Store: "books", Product: "atlas", Quantity: 2},
			{Store: "toys", Product: "dragon", Quantity: 1},
		},
		want: []Stop{
			{Store: "books", Items: []OrderItem{{Store: "books", Product: "atlas", Quantity: 2}}},
			{Store: "toys", Items: []OrderItem{
				{Store: "toys", Product: "dragon", Quantity: 1},
				{Store: "toys", Product: "wizard", Quantity: 1},
			}},
		},
	}, {
		name: "the same product twice is one line",
		items: []OrderItem{
			{Store: "toys", Product: "wizard", Quantity: 1},
			{Store: "toys", Product: "wizard", Quantity: 3},
		},
		want: []Stop{{Store: "toys", Items: []OrderItem{{Store: "toys", Product: "wizard", Quantity: 4}}}},
	}, {
		name:  "a quantity of zero is refused",
		items: []OrderItem{{Store: "toys", Product: "wizard"}},
		err:   ErrBadItem,
	}, {
		name: "an order with no items needs no stops",
		want: []Stop{},
	}}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got, err := planStops(tc.items)
			if !errors.Is(err, tc.err) {
				t.Fatalf("want %v, got %v", tc.err, err)
			}

			if !reflect.DeepEqual(got, tc.want) {
				t.Fatalf("want %+v, got %+v", tc.want, got)
			}
		})
	}
}

func TestCommands(t *testing.T) {
	// The depot is built by hand: its decisions need no connection.
	d := &Depot{lists: map[ShoppingListID]*ShoppingList{
		"done": {ID: "done", Status: Completed},
	}}

	create := `{"id":"list-1","order_id":"order-1","items":[{"store_id":"toys","product_id":"wizard","quantity":1}]}`

	tests := []struct {
		name    string
		decide  func([]byte) (Reply, error)
		payload string
		want    error
		stops   int
	}{
		{"create plans the stops", d.create, create, nil, 1},
		{"a redelivered create gets the first answer", d.create, `{"id":"list-1","order_id":"order-1"}`, nil, 1},
		{"create needs an order", d.create, `{"id":"list-2"}`, ErrIDBlank, 0},
		{"create refuses what is not JSON", d.create, `<xml/>`, ErrBadRequest, 0},
		{"cancel of an unknown list is not found", d.cancel, `{"id":"nope"}`, ErrNotFound, 0},
		{"a completed list cannot be canceled", d.cancel, `{"id":"done"}`, ErrCannotBeCanceled, 0},
		{"a pending list can be canceled", d.cancel, `{"id":"list-1"}`, nil, 0},
		{"a list is canceled once", d.cancel, `{"id":"list-1"}`, ErrCannotBeCanceled, 0},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			reply, err := tc.decide([]byte(tc.payload))
			if !errors.Is(err, tc.want) {
				t.Fatalf("want %v, got %v", tc.want, err)
			}

			if len(reply.Stops) != tc.stops {
				t.Fatalf("want %d stops, got %+v", tc.stops, reply.Stops)
			}
		})
	}
}

func TestErrorClassCrossesTheWire(t *testing.T) {
	// A rule violation arrives as its class, with its message.
	err := replyError(errorReply(ErrCannotBeCanceled))
	if !errors.Is(err, ErrBadRequest) || errors.Is(err, ErrInternal) {
		t.Fatalf("want ErrBadRequest, got %v", err)
	}

	// An error we did not classify arrives as internal, and its text stays
	// on the server.
	reply := errorReply(errors.New("dial tcp 10.0.0.7: refused"))
	if reply.Code != "internal" || reply.Message != ErrInternal.Error() {
		t.Fatalf("internal detail leaked: %+v", reply)
	}

	if !errors.Is(replyError(reply), ErrInternal) {
		t.Fatalf("want ErrInternal, got %v", replyError(reply))
	}
}

func TestQueueGroupIsOneToken(t *testing.T) {
	_, err := processOptions(QueueGroup("depot commands"))
	if !errors.Is(err, ErrBadRequest) {
		t.Fatalf("want ErrBadRequest, got %v", err)
	}
}

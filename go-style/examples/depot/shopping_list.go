package depot

import (
	"errors"
	"fmt"
	"sort"
)

// Ids are distinct types, as in baskets.
type (
	ShoppingListID string
	OrderID        string
	StoreID        string
	ProductID      string
)

// Error classes. Every error that leaves the depot is one of these, and
// the class is what crosses the wire (see errorCodes in depot.go).
var (
	ErrBadRequest = errors.New("bad request")
	ErrNotFound   = errors.New("not found")
	ErrInternal   = errors.New("internal error")
)

// The depot's own rules.
var (
	ErrCannotBeCanceled = fmt.Errorf("%w: the shopping list cannot be canceled", ErrBadRequest)
	ErrBadItem          = fmt.Errorf("%w: an item needs a store, a product and a quantity above zero", ErrBadRequest)
	ErrIDBlank          = fmt.Errorf("%w: an id is blank", ErrBadRequest)
)

// Status of a shopping list. The book has six; three are enough here.
type Status int

// A list is pending until a bot completes it or the order is canceled.
const (
	Pending Status = iota
	Completed
	Canceled
)

// OrderItem is one line of the order the list is created from.
type OrderItem struct {
	Store    StoreID   `json:"store_id"`
	Product  ProductID `json:"product_id"`
	Quantity int       `json:"quantity"`
}

// Stop is one store a bot visits, with what to pick up there.
type Stop struct {
	Store StoreID     `json:"store_id"`
	Items []OrderItem `json:"items"`
}

// ShoppingList is the aggregate.
type ShoppingList struct {
	ID     ShoppingListID
	Order  OrderID
	Stops  []Stop
	Status Status
}

// planStops turns order lines into the stops a bot makes. It is a pure
// transformation: data in, data out. One stop per store, one line per
// product, both sorted so the same order always gives the same plan.
func planStops(items []OrderItem) ([]Stop, error) {
	byStore := map[StoreID]map[ProductID]int{}

	for _, item := range items {
		if item.Store == "" || item.Product == "" || item.Quantity <= 0 {
			return nil, ErrBadItem
		}

		if byStore[item.Store] == nil {
			byStore[item.Store] = map[ProductID]int{}
		}

		byStore[item.Store][item.Product] += item.Quantity
	}

	stops := make([]Stop, 0, len(byStore))
	for store, products := range byStore {
		stop := Stop{Store: store}
		for product, quantity := range products {
			stop.Items = append(stop.Items, OrderItem{Store: store, Product: product, Quantity: quantity})
		}

		sort.Slice(stop.Items, func(i, j int) bool { return stop.Items[i].Product < stop.Items[j].Product })
		stops = append(stops, stop)
	}

	sort.Slice(stops, func(i, j int) bool { return stops[i].Store < stops[j].Store })

	return stops, nil
}

// Cancel stops a list that no bot has finished.
func (l *ShoppingList) Cancel() error {
	if l.Status != Pending {
		return ErrCannotBeCanceled
	}

	l.Status = Canceled

	return nil
}

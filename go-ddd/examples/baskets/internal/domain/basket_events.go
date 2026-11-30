package domain

// Domain events are facts in the past tense, as plain values. Aggregate
// methods return them; the application layer publishes them. The aggregate
// itself never publishes.

// BasketStarted is returned by Start.
type BasketStarted struct {
	BasketID   BasketID
	CustomerID CustomerID
}

// BasketCheckedOut is returned by Checkout. Ordering reacts to it.
type BasketCheckedOut struct {
	BasketID   BasketID
	CustomerID CustomerID
	PaymentID  PaymentID
	Items      []Item
}

// BasketCanceled is returned by Cancel.
type BasketCanceled struct {
	BasketID BasketID
}

// Package domain holds the Basket aggregate from MallBots: every rule about
// a customer's basket, and no I/O. It imports nothing from the layers
// around it.
package domain

import (
	"errors"
	"fmt"
)

// Value objects: each kind of id is its own type, compared by value.
// Passing a PaymentID where a CustomerID is wanted does not build.
type (
	BasketID   string
	CustomerID string
	StoreID    string
	ProductID  string
	PaymentID  string
)

// Error classes. Every domain error belongs to one.
var (
	ErrBadRequest = errors.New("bad request")
	ErrNotFound   = errors.New("not found")
)

// The rules, one sentinel each, in the language of the domain.
var (
	ErrBasketHasNoItems        = fmt.Errorf("%w: the basket has no items", ErrBadRequest)
	ErrBasketCannotBeModified  = fmt.Errorf("%w: the basket cannot be modified", ErrBadRequest)
	ErrBasketCannotBeCancelled = fmt.Errorf("%w: the basket cannot be cancelled", ErrBadRequest)
	ErrQuantityMustBePositive  = fmt.Errorf("%w: the item quantity must be positive", ErrBadRequest)
	ErrCustomerIDCannotBeBlank = fmt.Errorf("%w: the customer id cannot be blank", ErrBadRequest)
	ErrPaymentIDCannotBeBlank  = fmt.Errorf("%w: the payment id cannot be blank", ErrBadRequest)
	ErrBasketNotFound          = fmt.Errorf("%w: the basket", ErrNotFound)
)

// Item is a value object: one product in a basket. ProductPrice is in cents.
type Item struct {
	StoreID      StoreID
	ProductID    ProductID
	ProductPrice int64
	Quantity     int
}

// Basket is the aggregate root. Items are changed only through it, so the
// rules below cannot be bypassed.
type Basket struct {
	ID         BasketID
	CustomerID CustomerID
	PaymentID  PaymentID
	Items      map[ProductID]Item
	Status     BasketStatus
}

// NewBasket returns a basket nobody has started.
func NewBasket(id BasketID) *Basket {
	return &Basket{ID: id, Items: map[ProductID]Item{}}
}

// Start opens the basket for a customer.
func (b *Basket) Start(customerID CustomerID) (BasketStarted, error) {
	if b.Status != BasketUnknown {
		return BasketStarted{}, ErrBasketCannotBeModified
	}

	if customerID == "" {
		return BasketStarted{}, ErrCustomerIDCannotBeBlank
	}

	b.CustomerID = customerID
	b.Status = BasketIsOpen

	return BasketStarted{BasketID: b.ID, CustomerID: customerID}, nil
}

// AddItem adds a product, or raises the quantity if it is already there.
func (b *Basket) AddItem(item Item) error {
	if b.Status != BasketIsOpen {
		return ErrBasketCannotBeModified
	}

	if item.Quantity <= 0 {
		return ErrQuantityMustBePositive
	}

	existing, ok := b.Items[item.ProductID]
	if ok {
		item.Quantity += existing.Quantity
	}

	b.Items[item.ProductID] = item

	return nil
}

// RemoveItem lowers a product's quantity and drops it at zero. Removing a
// product that is not in the basket is not an error.
func (b *Basket) RemoveItem(productID ProductID, quantity int) error {
	if b.Status != BasketIsOpen {
		return ErrBasketCannotBeModified
	}

	if quantity <= 0 {
		return ErrQuantityMustBePositive
	}

	item, ok := b.Items[productID]
	if !ok {
		return nil
	}

	item.Quantity -= quantity
	if item.Quantity <= 0 {
		delete(b.Items, productID)

		return nil
	}

	b.Items[productID] = item

	return nil
}

// Checkout closes the basket against a payment.
func (b *Basket) Checkout(paymentID PaymentID) (BasketCheckedOut, error) {
	if b.Status != BasketIsOpen {
		return BasketCheckedOut{}, ErrBasketCannotBeModified
	}

	if len(b.Items) == 0 {
		return BasketCheckedOut{}, ErrBasketHasNoItems
	}

	if paymentID == "" {
		return BasketCheckedOut{}, ErrPaymentIDCannotBeBlank
	}

	b.PaymentID = paymentID
	b.Status = BasketIsCheckedOut

	event := BasketCheckedOut{BasketID: b.ID, CustomerID: b.CustomerID, PaymentID: paymentID}
	for _, item := range b.Items {
		event.Items = append(event.Items, item)
	}

	return event, nil
}

// Cancel abandons an open basket.
func (b *Basket) Cancel() (BasketCanceled, error) {
	if b.Status != BasketIsOpen {
		return BasketCanceled{}, ErrBasketCannotBeCancelled
	}

	b.Items = map[ProductID]Item{}
	b.Status = BasketIsCanceled

	return BasketCanceled{BasketID: b.ID}, nil
}

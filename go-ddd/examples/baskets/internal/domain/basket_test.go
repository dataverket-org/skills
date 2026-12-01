package domain

import (
	"errors"
	"testing"
)

// Unit tests cover the rules written in basket.go and nothing else. Each
// case is named for the rule it pins. Nothing here needs a mock: the
// aggregate does no I/O, and what it decides comes back as plain values.

func openBasket(t *testing.T, items ...Item) *Basket {
	t.Helper()

	b := NewBasket("basket-1")

	_, err := b.Start("customer-1")
	if err != nil {
		t.Fatal(err)
	}

	for _, item := range items {
		err = b.AddItem(item)
		if err != nil {
			t.Fatal(err)
		}
	}

	return b
}

// wizard is the item most tests put in a basket. It is a function, so no
// test can change it for another.
func wizard() Item {
	return Item{StoreID: "store-1", ProductID: "wizard", ProductPrice: 999, Quantity: 2}
}

func TestBasketRulesByStatus(t *testing.T) {
	steps := map[string]func(*Basket) error{
		"start":    func(b *Basket) error { _, err := b.Start("customer-2"); return err },
		"add":      func(b *Basket) error { return b.AddItem(wizard()) },
		"remove":   func(b *Basket) error { return b.RemoveItem("wizard", 1) },
		"checkout": func(b *Basket) error { _, err := b.Checkout("payment-1"); return err },
		"cancel":   func(b *Basket) error { _, err := b.Cancel(); return err },
	}

	tests := []struct {
		name   string
		status BasketStatus
		step   string
		want   error
	}{
		{"a basket is started once", BasketIsOpen, "start", ErrBasketCannotBeModified},
		{"a checked out basket cannot gain items", BasketIsCheckedOut, "add", ErrBasketCannotBeModified},
		{"a canceled basket cannot lose items", BasketIsCanceled, "remove", ErrBasketCannotBeModified},
		{"a basket is checked out once", BasketIsCheckedOut, "checkout", ErrBasketCannotBeModified},
		{"a checked out basket cannot be canceled", BasketIsCheckedOut, "cancel", ErrBasketCannotBeCancelled},
		{"a basket nobody started cannot be canceled", BasketUnknown, "cancel", ErrBasketCannotBeCancelled},
		{"an open basket can be canceled", BasketIsOpen, "cancel", nil},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			b := openBasket(t, wizard())
			b.Status = tc.status

			err := steps[tc.step](b)
			if !errors.Is(err, tc.want) {
				t.Fatalf("want %v, got %v", tc.want, err)
			}
		})
	}
}

func TestBasketQuantities(t *testing.T) {
	b := openBasket(t, wizard())

	// Adding the same product again raises its quantity.
	err := b.AddItem(wizard())
	if err != nil || b.Items["wizard"].Quantity != 4 {
		t.Fatalf("want quantity 4, got %d (%v)", b.Items["wizard"].Quantity, err)
	}

	// One left is still in the basket.
	err = b.RemoveItem("wizard", 3)
	if err != nil || b.Items["wizard"].Quantity != 1 {
		t.Fatalf("want quantity 1, got %d (%v)", b.Items["wizard"].Quantity, err)
	}

	// Zero left is gone, and removing more than is there does not go negative.
	err = b.RemoveItem("wizard", 5)
	if err != nil || len(b.Items) != 0 {
		t.Fatalf("want an empty basket, got %v (%v)", b.Items, err)
	}

	// A quantity of zero is refused, and is a bad request.
	err = b.AddItem(Item{ProductID: "wizard"})
	if !errors.Is(err, ErrQuantityMustBePositive) || !errors.Is(err, ErrBadRequest) {
		t.Fatalf("want ErrQuantityMustBePositive, got %v", err)
	}
}

func TestBasketCheckout(t *testing.T) {
	// An empty basket cannot be checked out.
	_, err := openBasket(t).Checkout("payment-1")
	if !errors.Is(err, ErrBasketHasNoItems) {
		t.Fatalf("want ErrBasketHasNoItems, got %v", err)
	}

	// A payment is required.
	_, err = openBasket(t, wizard()).Checkout("")
	if !errors.Is(err, ErrPaymentIDCannotBeBlank) {
		t.Fatalf("want ErrPaymentIDCannotBeBlank, got %v", err)
	}

	// The event carries what ordering needs to build the order.
	event, err := openBasket(t, wizard()).Checkout("payment-1")
	if err != nil {
		t.Fatal(err)
	}

	if event.CustomerID != "customer-1" || event.PaymentID != "payment-1" || len(event.Items) != 1 || event.Items[0] != wizard() {
		t.Fatalf("unexpected event: %+v", event)
	}
}

func TestBasketStartNeedsACustomer(t *testing.T) {
	_, err := NewBasket("basket-1").Start("")
	if !errors.Is(err, ErrCustomerIDCannotBeBlank) {
		t.Fatalf("want ErrCustomerIDCannotBeBlank, got %v", err)
	}
}

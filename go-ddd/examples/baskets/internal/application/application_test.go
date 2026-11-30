package application_test

import (
	"context"
	"errors"
	"testing"

	"mallbots/baskets/internal/application"
	"mallbots/baskets/internal/domain"
	"mallbots/baskets/internal/memory"
)

// The use case runs against a real repository and a publisher that records
// what it was given. No mock, no expected-call list: the test looks at what
// was stored and what was published. The basket's own rules are pinned in
// the domain package and are not replayed here.

func TestCheckoutBasket(t *testing.T) {
	ctx := context.Background()
	baskets := memory.NewBasketRepository()

	// Arrange an open basket with one item.
	basket := domain.NewBasket("basket-1")
	_, err := basket.Start("customer-1")
	if err == nil {
		err = basket.AddItem(domain.Item{StoreID: "store-1", ProductID: "wizard", Quantity: 1})
	}

	if err == nil {
		err = baskets.Save(ctx, basket)
	}

	if err != nil {
		t.Fatal(err)
	}

	// Changes that were never saved are not seen by the next Load.
	basket.Items["dragon"] = domain.Item{ProductID: "dragon", Quantity: 1}

	loaded, err := baskets.Load(ctx, "basket-1")
	if err != nil || len(loaded.Items) != 1 {
		t.Fatalf("unsaved change leaked into the repository: %+v (%v)", loaded, err)
	}

	// The same holds for a basket that was loaded and changed.
	loaded.Items["dragon"] = domain.Item{ProductID: "dragon", Quantity: 1}

	loaded, err = baskets.Load(ctx, "basket-1")
	if err != nil || len(loaded.Items) != 1 {
		t.Fatalf("unsaved change to a loaded basket leaked: %+v (%v)", loaded, err)
	}

	// The event goes out after the basket is saved as checked out.
	var published []domain.BasketCheckedOut

	app := application.New(baskets, func(ctx context.Context, event domain.BasketCheckedOut) error {
		saved, err := baskets.Load(ctx, event.BasketID)
		if err != nil || saved.Status != domain.BasketIsCheckedOut {
			t.Fatalf("published before the basket was saved: %+v (%v)", saved, err)
		}

		published = append(published, event)

		return nil
	})

	err = app.CheckoutBasket(ctx, application.CheckoutBasket{ID: "basket-1", PaymentID: "payment-1"})
	if err != nil || len(published) != 1 {
		t.Fatalf("want one event, got %d (%v)", len(published), err)
	}

	// A refused checkout publishes nothing, and the rule's error survives.
	err = app.CheckoutBasket(ctx, application.CheckoutBasket{ID: "basket-1", PaymentID: "payment-2"})
	if !errors.Is(err, domain.ErrBasketCannotBeModified) || len(published) != 1 {
		t.Fatalf("want ErrBasketCannotBeModified and no new event, got %v, %d events", err, len(published))
	}

	// The refusal changed nothing in the repository.
	saved, err := baskets.Load(ctx, "basket-1")
	if err != nil || saved.PaymentID != "payment-1" {
		t.Fatalf("stored basket changed: %+v (%v)", saved, err)
	}

	// An unknown basket is not found.
	err = app.CheckoutBasket(ctx, application.CheckoutBasket{ID: "nope", PaymentID: "payment-1"})
	if !errors.Is(err, domain.ErrBasketNotFound) || !errors.Is(err, domain.ErrNotFound) {
		t.Fatalf("want ErrBasketNotFound, got %v", err)
	}
}

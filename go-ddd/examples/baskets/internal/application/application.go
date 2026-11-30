// Package application holds the use cases. A use case loads an aggregate,
// lets it decide, saves it and publishes what happened. No rule about
// baskets lives here.
package application

import (
	"context"
	"fmt"

	"mallbots/baskets/internal/domain"
)

// CheckoutBasket is a command: a request, in the imperative.
type CheckoutBasket struct {
	ID        domain.BasketID
	PaymentID domain.PaymentID
}

// Publisher sends a domain event to whoever listens.
type Publisher func(ctx context.Context, event domain.BasketCheckedOut) error

// Application is the application service for baskets.
type Application struct {
	baskets domain.BasketRepository
	publish Publisher
}

// New returns the application service.
func New(baskets domain.BasketRepository, publish Publisher) Application {
	return Application{baskets: baskets, publish: publish}
}

// CheckoutBasket checks a basket out. The one decision made here is the
// order: the basket is saved before anyone is told.
func (a Application) CheckoutBasket(ctx context.Context, cmd CheckoutBasket) error {
	basket, err := a.baskets.Load(ctx, cmd.ID)
	if err != nil {
		return fmt.Errorf("load basket %q: %w", cmd.ID, err)
	}

	event, err := basket.Checkout(cmd.PaymentID)
	if err != nil {
		return fmt.Errorf("check out basket %q: %w", cmd.ID, err)
	}

	err = a.baskets.Save(ctx, basket)
	if err != nil {
		return fmt.Errorf("save basket %q: %w", cmd.ID, err)
	}

	err = a.publish(ctx, event)
	if err != nil {
		return fmt.Errorf("publish checkout of basket %q: %w", cmd.ID, err)
	}

	return nil
}

package domain

import "context"

// BasketRepository is the port the application layer loads and saves
// baskets through. It is declared here, beside the aggregate, and
// implemented by an adapter package (see ../memory). Only aggregates get a
// repository, and it deals in whole aggregates.
type BasketRepository interface {
	// Load returns ErrBasketNotFound when there is no such basket.
	Load(ctx context.Context, basketID BasketID) (*Basket, error)
	Save(ctx context.Context, basket *Basket) error
}

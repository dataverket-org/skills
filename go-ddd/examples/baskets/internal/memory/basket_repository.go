// Package memory is an adapter: it implements the domain's repository
// ports in memory. A postgres package would sit beside it and implement
// the same interface.
package memory

import (
	"context"
	"sync"

	"mallbots/baskets/internal/domain"
)

// BasketRepository keeps baskets in a map.
type BasketRepository struct {
	mu      sync.Mutex
	baskets map[domain.BasketID]domain.Basket
}

// The compiler checks the adapter against the port.
var _ domain.BasketRepository = (*BasketRepository)(nil)

// NewBasketRepository returns an empty repository.
func NewBasketRepository() *BasketRepository {
	return &BasketRepository{baskets: map[domain.BasketID]domain.Basket{}}
}

// Load returns a copy, so changes that are never saved are never seen.
func (r *BasketRepository) Load(_ context.Context, basketID domain.BasketID) (*domain.Basket, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	basket, ok := r.baskets[basketID]
	if !ok {
		return nil, domain.ErrBasketNotFound
	}

	basket.Items = copyItems(basket.Items)

	return &basket, nil
}

// Save stores the whole aggregate.
func (r *BasketRepository) Save(_ context.Context, basket *domain.Basket) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	saved := *basket
	saved.Items = copyItems(basket.Items)
	r.baskets[basket.ID] = saved

	return nil
}

func copyItems(items map[domain.ProductID]domain.Item) map[domain.ProductID]domain.Item {
	out := make(map[domain.ProductID]domain.Item, len(items))
	for id, item := range items {
		out[id] = item
	}

	return out
}

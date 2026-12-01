//go:build e2e

package depot_test

import (
	"errors"
	"testing"
	"time"

	"github.com/nats-io/nats-server/v2/server"
	"github.com/nats-io/nats.go"

	"mallbots/depot"
)

// End-to-end tests run the real Depot, built by New, against a real
// nats-server, and drive it through Client as another module would. Each
// scenario is one promise the depot makes. Nothing here checks what NATS
// promises, and the rules already pinned in depot_test.go are not replayed.
//
// The package is depot_test, so the compiler keeps these tests on the
// exported API.

// env is one deployment the depot claims to work in. Scenarios are written
// once and run in every env.
type env struct {
	name   string
	server server.Options
	client []nats.Option
}

func TestE2E(t *testing.T) {
	envs := []env{
		{name: "open"},
		{name: "token", server: server.Options{Authorization: "s3cret"}, client: []nats.Option{nats.Token("s3cret")}},
	}

	scenarios := []struct {
		promise string
		run     func(t *testing.T, url string, e env)
	}{
		{"an order becomes stops and can be canceled", createThenCancel},
		{"a refusal reaches the client as its class", refusalKeepsClass},
		{"stop ends the depot and leaves the connection", stopKeepsConnection},
	}

	for _, e := range envs {
		for _, sc := range scenarios {
			t.Run(e.name+"/"+sc.promise, func(t *testing.T) {
				// A server per scenario: nothing one scenario leaves behind
				// can answer for the next.
				sc.run(t, runServer(t, e.server), e)
			})
		}
	}
}

func createThenCancel(t *testing.T, url string, e env) {
	startDepot(t, url, e)
	client := depot.NewClient(connect(t, url, e))

	stops, err := client.CreateShoppingList(depot.CreateShoppingList{
		ID:    "list-1",
		Order: "order-1",
		Items: []depot.OrderItem{{Store: "toys", Product: "wizard", Quantity: 2}},
	})
	if err != nil {
		t.Fatal(err)
	}

	if len(stops) != 1 || stops[0].Store != "toys" || stops[0].Items[0].Quantity != 2 {
		t.Fatalf("unexpected stops: %+v", stops)
	}

	err = client.CancelShoppingList("list-1")
	if err != nil {
		t.Fatal(err)
	}
}

func refusalKeepsClass(t *testing.T, url string, e env) {
	reported := make(chan error, 1)
	startDepot(t, url, e, depot.OnError(func(err error) { reported <- err }))

	err := depot.NewClient(connect(t, url, e)).CancelShoppingList("nope")
	if !errors.Is(err, depot.ErrNotFound) {
		t.Fatalf("client: want ErrNotFound, got %v", err)
	}

	err = <-reported
	if !errors.Is(err, depot.ErrNotFound) {
		t.Fatalf("OnError: want ErrNotFound, got %v", err)
	}
}

func stopKeepsConnection(t *testing.T, url string, e env) {
	nc := connect(t, url, e)

	d, err := depot.New(nc)
	if err != nil {
		t.Fatal(err)
	}

	err = d.Stop()
	if err != nil {
		t.Fatal(err)
	}

	if !nc.IsConnected() {
		t.Fatal("Stop closed a connection it did not create")
	}

	err = depot.NewClient(nc).CancelShoppingList("list-1")
	if !errors.Is(err, nats.ErrNoResponders) {
		t.Fatalf("want no responders after Stop, got %v", err)
	}
}

// Helpers only arrange and clean up. They assert nothing about behaviour.

func runServer(t *testing.T, opts server.Options) string {
	t.Helper()

	opts.Host = "127.0.0.1"
	opts.Port = server.RANDOM_PORT

	s, err := server.NewServer(&opts)
	if err != nil {
		t.Fatal(err)
	}

	go s.Start()
	t.Cleanup(s.Shutdown)

	if !s.ReadyForConnections(5 * time.Second) {
		t.Fatal("nats-server did not start")
	}

	return s.ClientURL()
}

func connect(t *testing.T, url string, e env) *nats.Conn {
	t.Helper()

	nc, err := nats.Connect(url, e.client...)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(nc.Close)

	return nc
}

func startDepot(t *testing.T, url string, e env, opts ...depot.Option) {
	t.Helper()

	d, err := depot.New(connect(t, url, e), opts...)
	if err != nil {
		t.Fatal(err)
	}

	t.Cleanup(func() { _ = d.Stop() })
}

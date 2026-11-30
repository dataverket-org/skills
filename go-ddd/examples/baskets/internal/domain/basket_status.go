package domain

// BasketStatus is a closed set. A basket is loaded from storage, so its
// status is only known at run time: the aggregate's methods check it and
// the unit tests pin those checks.
type BasketStatus string

// The zero value is "unknown": a basket nobody has started.
const (
	BasketUnknown      BasketStatus = ""
	BasketIsOpen       BasketStatus = "open"
	BasketIsCanceled   BasketStatus = "canceled"
	BasketIsCheckedOut BasketStatus = "checked_out"
)

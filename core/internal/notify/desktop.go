package notify

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/tasks"
)

// shower puts a title and a body on the desktop.
type shower interface {
	show(ctx context.Context, title, body string) error
}

// DesktopNotifier shows notifications through the OS (ADR 0032 §3).
type DesktopNotifier struct{ shower shower }

// NewDesktopNotifier returns the notifier of the running OS.
func NewDesktopNotifier() *DesktopNotifier { return &DesktopNotifier{shower: platformShower()} }

// Notify implements tasks.Notifier.
func (d *DesktopNotifier) Notify(ctx context.Context, n tasks.Notification) error {
	title, body := DesktopText(n)
	return d.shower.show(ctx, title, body)
}

var _ tasks.Notifier = (*DesktopNotifier)(nil)

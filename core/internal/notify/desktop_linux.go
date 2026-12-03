package notify

import (
	"context"
	"fmt"

	"github.com/godbus/dbus/v5"
)

type osShower struct{}

func platformShower() shower { return osShower{} }

const (
	dbusNotifyDest      = "org.freedesktop.Notifications"
	dbusNotifyPath      = "/org/freedesktop/Notifications"
	dbusNotifyMethod    = "org.freedesktop.Notifications.Notify"
	dbusDefaultExpiryMS = int32(8000)
)

func (osShower) show(ctx context.Context, title, body string) error {
	conn, err := dbus.ConnectSessionBus(dbus.WithContext(ctx))
	if err != nil {
		return fmt.Errorf("desktop notification: session bus: %w", err)
	}
	defer func() { _ = conn.Close() }()
	call := conn.Object(dbusNotifyDest, dbusNotifyPath).CallWithContext(ctx, dbusNotifyMethod, 0,
		"Queravue", uint32(0), "", title, body, []string{}, map[string]dbus.Variant{}, dbusDefaultExpiryMS)
	if call.Err != nil {
		return fmt.Errorf("desktop notification: %w", call.Err)
	}
	return nil
}

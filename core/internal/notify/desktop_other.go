//go:build !darwin && !linux && !windows

package notify

import (
	"context"
	"errors"
)

type osShower struct{}

func platformShower() shower { return osShower{} }

func (osShower) show(context.Context, string, string) error {
	return errors.New("desktop notifications are not supported on this OS")
}

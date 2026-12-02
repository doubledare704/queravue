package schedule

import (
	"errors"
	"fmt"
	"time"
	_ "time/tzdata" // Windows has no system zone database.
)

// LoadZone resolves an IANA zone name. "Local" and the empty name are
// rejected because a stored schedule must not depend on the host.
func LoadZone(name string) (*time.Location, error) {
	if name == "" || name == "Local" {
		return nil, errors.New("schedule: a time zone must be an IANA name such as Europe/Kyiv")
	}
	loc, err := time.LoadLocation(name)
	if err != nil {
		return nil, fmt.Errorf("schedule: unknown time zone %q: %w", name, err)
	}
	return loc, nil
}

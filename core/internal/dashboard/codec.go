package dashboard

import (
	"errors"
	"strconv"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Decoded is a parsed dashboard file.
type Decoded struct {
	Dashboard *queravuev1.Dashboard
	// ReadOnly is set for a format_version this core does not know; Dashboard
	// then holds what could be read and is not validated.
	ReadOnly bool
}

// Decode parses and validates a dashboard file.
func Decode(data []byte) (*Decoded, *Error) {
	if len(data) > MaxFileBytes {
		return nil, newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE, "the file is larger than %d bytes", MaxFileBytes)
	}
	root, err := parseNode(data)
	if err != nil {
		return nil, err
	}
	d := &decoder{}
	dash := d.dashboard(root)
	if dash.GetFormatVersion() > FormatVersion {
		return &Decoded{Dashboard: dash, ReadOnly: true}, nil
	}
	if d.err != nil {
		return nil, d.err
	}
	if dash.GetFormatVersion() == 0 {
		return nil, invalid("format_version: required")
	}
	if err := Validate(dash); err != nil {
		return nil, err
	}
	return &Decoded{Dashboard: dash}, nil
}

// Encode validates dash and renders it. previous is the file being replaced,
// if any: its unknown keys are carried over, and a newer format_version in it
// is refused. An unreadable previous file is ignored.
func Encode(dash *queravuev1.Dashboard, previous []byte) ([]byte, *Error) {
	if dash.GetFormatVersion() > FormatVersion {
		return nil, unsupportedVersion()
	}
	if err := Validate(dash); err != nil {
		return nil, err
	}
	root := encodeDashboard(dash)
	if oversizedString(root) {
		return nil, invalid("a title, description, query or column name is longer than %d bytes", maxStringBytes)
	}
	if len(previous) > 0 && len(previous) <= MaxFileBytes {
		if old, err := parseNode(previous); err == nil {
			if v := old.get("format_version"); v != nil && v.kind == kindNumber && newerThanKnown(v.text) {
				return nil, unsupportedVersion()
			}
			carryUnknown(root, old, dashboardShape)
		}
	}
	out := root.render()
	if len(out) > MaxFileBytes {
		return nil, newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE, "the dashboard is larger than %d bytes", MaxFileBytes)
	}
	return out, nil
}

func newerThanKnown(version string) bool {
	n, err := strconv.ParseUint(version, 10, 64)
	if err != nil {
		return errors.Is(err, strconv.ErrRange)
	}
	return n > FormatVersion
}

func unsupportedVersion() *Error {
	e := newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION, "the file uses a newer dashboard format than this version of Queravue knows")
	e.Hint = "Update Queravue to edit this dashboard."
	return e
}

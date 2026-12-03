package notify_test

import (
	"net/http"
)

type hostRewriter struct{ addr string }

func (h hostRewriter) RoundTrip(req *http.Request) (*http.Response, error) {
	clone := req.Clone(req.Context())
	clone.URL.Scheme, clone.URL.Host = "http", h.addr
	return http.DefaultTransport.RoundTrip(clone)
}

func rewriteHost(addr string) *http.Client {
	return &http.Client{Transport: hostRewriter{addr}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
}

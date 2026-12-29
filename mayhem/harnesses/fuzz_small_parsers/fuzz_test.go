package fuzz_small_parsers

import (
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/cri-o/cri-o/internal/config/ulimits"
	"github.com/cri-o/cri-o/internal/lib/sandbox"
	"github.com/cri-o/cri-o/utils"
)

// FuzzSmallParsers drives three small parsers of user-supplied strings. The
// first input byte picks one, the rest is its input:
//   - 0: utils.ParseDuration (the "\n"-separated rest is parsed one by one),
//   - 1: ulimits.Config.LoadUlimits (crio.conf default_ulimits entries, "\n"-separated),
//   - 2: sandbox.ParseDNSOptions (pod dns config: servers, searches, options,
//     each a "\n"-separated line list separated by a "\x00").
func FuzzSmallParsers(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		if len(data) == 0 {
			return
		}

		which, rest := data[0]%3, data[1:]

		switch which {
		case 0:
			for _, s := range strings.Split(string(rest), "\n") {
				_, _ = utils.ParseDuration(s)
			}
		case 1:
			_ = ulimits.New().LoadUlimits(strings.Split(string(rest), "\n"))
		case 2:
			parts := bytes.SplitN(rest, []byte{0}, 3)
			lists := make([][]string, 3)

			for i, p := range parts {
				if len(p) > 0 {
					lists[i] = strings.Split(string(p), "\n")
				}
			}

			if len(lists[0])+len(lists[1])+len(lists[2]) == 0 {
				// Empty input copies the host /etc/resolv.conf: host state, not input.
				return
			}

			dir, err := os.MkdirTemp("", "dns-")
			if err != nil {
				panic(err)
			}
			defer os.RemoveAll(dir)

			_ = sandbox.ParseDNSOptions(lists[0], lists[1], lists[2], filepath.Join(dir, "resolv.conf"))
		}
	})
}

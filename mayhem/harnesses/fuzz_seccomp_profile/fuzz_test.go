package fuzz_seccomp_profile

import (
	"io"
	"os"
	"testing"

	"github.com/sirupsen/logrus"

	"github.com/cri-o/cri-o/internal/config/seccomp"
)

func init() {
	logrus.SetOutput(io.Discard)
}

// FuzzLoadProfile feeds bytes to CRI-O's seccomp JSON profile loader
// (Config.LoadProfile: decode, unknown/repeated member checks, entry checks).
func FuzzLoadProfile(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		tmp, err := os.CreateTemp("", "seccomp-*.json")
		if err != nil {
			panic(err)
		}
		defer os.Remove(tmp.Name())
		if _, err := tmp.Write(data); err != nil {
			panic(err)
		}
		if err := tmp.Close(); err != nil {
			panic(err)
		}
		// Fresh config per input: LoadProfile stores the profile in it.
		_ = seccomp.New().LoadProfile(tmp.Name())
	})
}

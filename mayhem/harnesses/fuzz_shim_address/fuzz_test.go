package fuzz_shim_address

import (
	"testing"

	"github.com/cri-o/cri-o/internal/oci"
)

// FuzzParseShimAddress parses the output of a VM runtime shim "start" command.
func FuzzParseShimAddress(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		_, _ = oci.ParseShimAddress(data)
	})
}

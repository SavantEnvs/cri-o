package fuzz_runtime_features

import (
	"testing"

	"github.com/cri-o/cri-o/pkg/config"
)

// FuzzLoadRuntimeFeatures parses the JSON "Features Structure" a runtime
// prints for `<runtime> features`.
func FuzzLoadRuntimeFeatures(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		r := &config.RuntimeHandler{}
		if err := r.LoadRuntimeFeatures(data); err == nil {
			_ = r.RuntimeSupportsIDMap()
			_ = r.RuntimeSupportsMountFlag("rro")
		}
	})
}

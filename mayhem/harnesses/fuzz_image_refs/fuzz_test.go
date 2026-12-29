package fuzz_image_refs

import (
	"testing"

	"github.com/cri-o/cri-o/internal/storage"
	"github.com/cri-o/cri-o/internal/storage/references"
)

// FuzzParseImageRefs parses image IDs and image references as sent by the
// kubelet over CRI.
func FuzzParseImageRefs(f *testing.F) {
	f.Fuzz(func(t *testing.T, s string) {
		if id, err := storage.ParseStorageImageIDFromOutOfProcessData(s); err == nil {
			_ = id.IDStringForOutOfProcessConsumptionOnly()
		}
		if ref, err := references.ParseRegistryImageReferenceFromOutOfProcessData(s); err == nil {
			_ = ref.StringForOutOfProcessConsumptionOnly()
		}
	})
}

package fuzz_device_annotation

import (
	"bytes"
	"testing"

	"github.com/cri-o/cri-o/internal/config/device"
)

// FuzzDevicesFromAnnotation parses the io.kubernetes.cri-o.Device pod
// annotation. Input: annotation, optionally followed by "\n" and a comma
// separated allowed_devices list.
func FuzzDevicesFromAnnotation(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		ann, allowed, hasAllowed := bytes.Cut(data, []byte("\n"))
		var allowedDevices []string
		if hasAllowed {
			for _, a := range bytes.Split(allowed, []byte(",")) {
				allowedDevices = append(allowedDevices, string(a))
			}
		}
		_, _ = device.DevicesFromAnnotation(string(ann), allowedDevices)
	})
}

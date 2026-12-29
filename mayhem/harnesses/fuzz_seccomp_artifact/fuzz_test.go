package fuzz_seccomp_artifact

import (
	"testing"

	rspec "github.com/opencontainers/runtime-spec/specs-go"
	"sigs.k8s.io/security-profiles-merger/seccomp"
)

// FuzzParseSeccompArtifact runs the two library calls that the unexported
// securityprofile.parseSeccomp makes on a pulled seccomp profile layer
// (internal/securityprofile/securityprofile.go: seccomp.UnmarshalStrict, then
// seccomp.ValidateArtifact). parseSeccomp itself, and the archive pre-check
// before them, cannot be imported from outside its package without an
// in-package file in an upstream directory; its only exported callers pull from
// a registry.
func FuzzParseSeccompArtifact(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		profile := &rspec.LinuxSeccomp{}
		if err := seccomp.UnmarshalStrict(data, profile); err != nil {
			return
		}
		_ = seccomp.ValidateArtifact(profile)
	})
}

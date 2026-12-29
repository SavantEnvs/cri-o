package fuzz_apparmor

import (
	"bytes"
	"io"
	"testing"

	"github.com/sirupsen/logrus"
	runtimeapi "k8s.io/cri-api/pkg/apis/runtime/v1"

	"github.com/cri-o/cri-o/internal/config/apparmor"
)

func init() {
	logrus.SetOutput(io.Discard)
}

// FuzzApply resolves the AppArmor profile of a CRI LinuxContainerSecurityContext.
// Input: first byte selects the profile type; the rest is
// "<deprecated apparmor_profile>\n<localhost_ref>".
func FuzzApply(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		if len(data) == 0 {
			return
		}
		dep, ref, _ := bytes.Cut(data[1:], []byte("\n"))
		sc := &runtimeapi.LinuxContainerSecurityContext{
			ApparmorProfile: string(dep),
		}
		switch data[0] % 4 {
		case 0: // only the deprecated field
		case 1:
			sc.Apparmor = &runtimeapi.SecurityProfile{
				ProfileType: runtimeapi.SecurityProfile_RuntimeDefault,
			}
		case 2:
			sc.Apparmor = &runtimeapi.SecurityProfile{
				ProfileType: runtimeapi.SecurityProfile_Localhost, LocalhostRef: string(ref),
			}
		case 3:
			sc.Apparmor = &runtimeapi.SecurityProfile{
				ProfileType: runtimeapi.SecurityProfile_Unconfined, LocalhostRef: string(ref),
			}
		}
		_, _ = apparmor.New().Apply(sc)
	})
}

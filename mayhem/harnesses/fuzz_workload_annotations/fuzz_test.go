package fuzz_workload_annotations

import (
	"bytes"
	"testing"

	"github.com/opencontainers/runtime-tools/generate"

	"github.com/cri-o/cri-o/pkg/config"
)

// FuzzMutateSpecGivenAnnotations feeds a pod annotation value to the workload
// resource override path (Workloads.MutateSpecGivenAnnotations, which reaches the
// unexported resourcesFromAnnotation). Input: the annotation value (JSON), then
// optionally "\n" and a container name.
func FuzzMutateSpecGivenAnnotations(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		value, name, _ := bytes.Cut(data, []byte("\n"))
		ctrName := string(name)

		workloads := config.Workloads{
			"w": &config.WorkloadConfig{
				ActivationAnnotation: "io.crio/workload",
				AnnotationPrefix:     "io.crio.workload-resources",
				Resources: &config.Resources{
					CPUShares: 512,
					CPULimit:  250,
					CPUSet:    "0-1",
				},
			},
		}
		annotations := map[string]string{
			"io.crio/workload":                          "",
			"io.crio.workload-resources/" + ctrName: string(value),
		}

		specgen, err := generate.New("linux")
		if err != nil {
			panic(err)
		}

		_ = workloads.MutateSpecGivenAnnotations(ctrName, &specgen, annotations)
	})
}

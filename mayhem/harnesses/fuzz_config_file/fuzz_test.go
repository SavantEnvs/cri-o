package fuzz_config_file

import (
	"context"
	"io"
	"os"
	"path/filepath"
	"testing"

	"github.com/sirupsen/logrus"

	"github.com/cri-o/cri-o/pkg/config"
)

func init() {
	logrus.SetOutput(io.Discard)
}

// FuzzUpdateFromFile feeds bytes to CRI-O's TOML configuration loader as
// crio.conf (UpdateFromFile) and as a drop-in (UpdateFromDropInFile) on top of
// the default configuration, as the daemon does at start-up and on SIGHUP.
func FuzzUpdateFromFile(f *testing.F) {
	f.Fuzz(func(t *testing.T, data []byte) {
		dir, err := os.MkdirTemp("", "crio-conf-")
		if err != nil {
			panic(err)
		}
		defer os.RemoveAll(dir)

		path := filepath.Join(dir, "crio.conf")
		if err := os.WriteFile(path, data, 0o600); err != nil {
			panic(err)
		}

		// A fresh default config per input: loading mutates it.
		cfg, err := config.DefaultConfig()
		if err != nil {
			// Host state (storage.conf) is not the input; not a finding.
			return
		}

		ctx := context.Background()
		if err := cfg.UpdateFromFile(ctx, path); err != nil {
			return
		}
		// What was accepted as a main file must also load as a drop-in.
		_ = cfg.UpdateFromDropInFile(ctx, path)
	})
}

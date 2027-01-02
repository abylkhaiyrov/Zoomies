package runner

import (
	"encoding/json"
	"errors"
	"maps"
	"slices"
	"strings"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/tempo"
)

const (
	MaxManifestBytes = 64 * 1024
	MaxIDLength      = 64
)

var (
	ErrManifestTooLarge = errors.New("manifest-too-large")
	ErrManifestInvalid  = errors.New("manifest-invalid")
	ErrInvalidID        = errors.New("invalid-id")
	ErrSpeedFactor      = errors.New("speed-factor-out-of-range")
)

type Name struct {
	Plain string
	Table map[string]string
}

func (n Name) Resolve(languages []string) string {
	if n.Table == nil {
		return n.Plain
	}
	for _, language := range languages {
		code := language
		for {
			if hit := n.Table[code]; hit != "" {
				return hit
			}
			dash := strings.LastIndexByte(code, '-')
			if dash < 0 {
				break
			}
			code = code[:dash]
		}
	}
	if english := n.Table["en"]; english != "" {
		return english
	}
	for _, key := range slices.Sorted(maps.Keys(n.Table)) {
		if n.Table[key] != "" {
			return n.Table[key]
		}
	}
	return ""
}

type Manifest struct {
	ID          string
	Name        Name
	Template    bool
	SpeedFactor float64
	Author      string
}

func Parse(data []byte, folder string) (Manifest, error) {
	manifest := Manifest{ID: folder, Name: Name{Plain: folder}, Template: true, SpeedFactor: 1}
	if len(data) > MaxManifestBytes {
		return manifest, ErrManifestTooLarge
	}
	if data != nil {
		var fields map[string]json.RawMessage
		if json.Unmarshal(data, &fields) != nil || fields == nil {
			return manifest, ErrManifestInvalid
		}
		targets := map[string]any{
			"id": &manifest.ID, "template": &manifest.Template,
			"speedFactor": &manifest.SpeedFactor, "author": &manifest.Author,
		}
		for key, target := range targets {
			if raw, found := fields[key]; found && json.Unmarshal(raw, target) != nil {
				return manifest, ErrManifestInvalid
			}
		}
		if raw, found := fields["name"]; found {
			name, err := parseName(raw)
			if err != nil {
				return manifest, err
			}
			manifest.Name = name
		}
	}
	if !IsValidID(manifest.ID) {
		return manifest, ErrInvalidID
	}
	if manifest.SpeedFactor < tempo.MinSpeedFactor || manifest.SpeedFactor > tempo.MaxSpeedFactor {
		return manifest, ErrSpeedFactor
	}
	return manifest, nil
}

func parseName(raw json.RawMessage) (Name, error) {
	var value any
	if json.Unmarshal(raw, &value) != nil {
		return Name{}, ErrManifestInvalid
	}
	switch typed := value.(type) {
	case string:
		return Name{Plain: typed}, nil
	case map[string]any:
		table := map[string]string{}
		for language, text := range typed {
			title, ok := text.(string)
			if !ok {
				return Name{}, ErrManifestInvalid
			}
			table[language] = title
		}
		return Name{Table: table}, nil
	}
	return Name{}, ErrManifestInvalid
}

func IsValidID(id string) bool {
	if id == "" || len(id) > MaxIDLength {
		return false
	}
	for _, b := range []byte(id) {
		if !(b >= '0' && b <= '9' || b >= 'A' && b <= 'Z' || b >= 'a' && b <= 'z' || b == '-' || b == '_') {
			return false
		}
	}
	return true
}

package runner

import (
	"errors"
	"strings"
	"testing"
)

func TestManifestDefaultsWithoutAFile(t *testing.T) {
	manifest, err := Parse(nil, "horse")
	if err != nil || manifest.ID != "horse" || !manifest.Template || manifest.SpeedFactor != 1 ||
		manifest.Name.Resolve(nil) != "horse" {
		t.Errorf("%+v %v", manifest, err)
	}
}

func TestManifestFieldsAreRead(t *testing.T) {
	data := `{"id":"my-horse","name":{"en":"Horse","ru":"Лошадь"},"template":false,
	 "speedFactor":1.5,"author":"someone"}`
	manifest, err := Parse([]byte(data), "horse")
	if err != nil || manifest.ID != "my-horse" || manifest.Template || manifest.SpeedFactor != 1.5 ||
		manifest.Name.Resolve([]string{"ru"}) != "Лошадь" || manifest.Author != "someone" {
		t.Errorf("%+v %v", manifest, err)
	}
}

func TestNameFallsBackByLanguage(t *testing.T) {
	name := Name{Table: map[string]string{"en": "Cat", "zh-Hans": "猫", "es": ""}}
	for languages, want := range map[string]string{"zh-Hans-CN": "猫", "ru-RU": "Cat", "es": "Cat"} {
		if got := name.Resolve([]string{languages}); got != want {
			t.Errorf("%s: %s", languages, got)
		}
	}
	other := Name{Table: map[string]string{"ru": "Кот", "de": "Katze"}}
	if other.Resolve([]string{"fr"}) != "Katze" {
		t.Error("first by key")
	}
	if (Name{Table: map[string]string{}}).Resolve(nil) != "" {
		t.Error("empty table")
	}
}

func TestBrokenManifestsAreRejected(t *testing.T) {
	cases := map[string]error{
		`not json`:                 ErrManifestInvalid,
		`null`:                     ErrManifestInvalid,
		`{"name":5}`:               ErrManifestInvalid,
		`{"name":{"en":5}}`:        ErrManifestInvalid,
		`{"template":"yes"}`:       ErrManifestInvalid,
		`{"id":"a b"}`:             ErrInvalidID,
		`{"id":""}`:                ErrInvalidID,
		`{"speedFactor":9}`:        ErrSpeedFactor,
		`{"speedFactor":0.1}`:      ErrSpeedFactor,
		strings.Repeat(" ", 1<<17): ErrManifestTooLarge,
	}
	for data, want := range cases {
		if _, err := Parse([]byte(data), "cat"); !errors.Is(err, want) {
			t.Errorf("%.30q: %v", data, err)
		}
	}
}

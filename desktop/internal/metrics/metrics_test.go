package metrics

import (
	"bytes"
	"os"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"
	"unicode/utf16"
)

const full = `{"id":"claude-limit","title":"Claude Code limit","value":42,"max":100,"unit":"%",
 "level":"warning","updatedAt":"2026-12-21T12:00:00+05:00","ttl":600}`

func file(list string, version ...int) string {
	number := 1
	if len(version) > 0 {
		number = version[0]
	}
	return `{"schemaVersion":` + strconv.Itoa(number) + `,"metrics":[` + list + `]}`
}

func must(t *testing.T, text string) []Metric {
	t.Helper()
	list, failure := Parse([]byte(text))
	if failure != nil {
		t.Fatal(failure)
	}
	return list
}

func expect(t *testing.T, text string, want FileError) {
	t.Helper()
	_, failure := Parse([]byte(text))
	if failure == nil || *failure != want {
		t.Errorf("%q: got %v, want %v", text, failure, want)
	}
}

func invalid(path string) FileError { return FileError{Code: InvalidField, Detail: path} }

func pointer[T any](value T) *T { return &value }

func TestParsesFullMetric(t *testing.T) {
	metric := must(t, file(full))[0]
	fraction, ok := metric.LoadFraction()
	if metric.ID != "claude-limit" || metric.Value != NumberValue(42) || *metric.Max != 100 ||
		metric.Level != Warning || *metric.TTL != 600 || metric.UpdatedAt.Unix() != 1_797_836_400 ||
		!ok || fraction != 0.42 {
		t.Errorf("unexpected metric %+v", metric)
	}
}

func TestMinimalMetricAndTextValue(t *testing.T) {
	metric := must(t, file(`{"id":"a","title":"A","value":"ok"}`))[0]
	if _, ok := metric.LoadFraction(); ok || metric.Value != TextValue("ok") || metric.Level != Normal {
		t.Errorf("unexpected metric %+v", metric)
	}
	if metric.DisplayValue("en_US") != "ok" {
		t.Error(metric.DisplayValue("en_US"))
	}
}

func TestFractionalSecondsDate(t *testing.T) {
	metric := must(t, file(`{"id":"a","title":"A","value":1,"updatedAt":"2026-12-21T12:00:00.250Z"}`))[0]
	if metric.UpdatedAt.IsZero() {
		t.Error("no date")
	}
	if _, ok := ParseDate("yesterday"); ok {
		t.Error("parsed yesterday")
	}
}

func TestRejectsBrokenFiles(t *testing.T) {
	expect(t, "{not json", FileError{Code: InvalidJSON})
	expect(t, "", FileError{Code: InvalidJSON})
	expect(t, "[]", invalid("$"))
	expect(t, file("", 2), FileError{Code: UnsupportedSchema, Detail: "2"})
	expect(t, `{"metrics":[]}`, invalid("schemaVersion"))
	expect(t, `{"schemaVersion":1}`, invalid("metrics"))
	expect(t, file(`{"id":"a","title":"A"}`), invalid("metrics.0.value"))
	expect(t, file(`{"id":"a","title":"A","value":[1]}`), invalid("metrics.0.value"))
	expect(t, file(`{"id":"a","title":"A","value":1,"level":"loud"}`), invalid("metrics.0.level"))
}

func TestFieldValidation(t *testing.T) {
	field := func(extra, id, title string) string {
		return file(`{"id":"` + id + `","title":"` + title + `","value":1` + extra + `}`)
	}
	expect(t, field("", "Bad_ID", "A"), invalid("metrics.0.id"))
	expect(t, field("", strings.Repeat("a", 33), "A"), invalid("metrics.0.id"))
	expect(t, field("", "a", ""), invalid("metrics.0.title"))
	expect(t, field("", "a", strings.Repeat("t", 41)), invalid("metrics.0.title"))
	expect(t, field(`,"unit":"123456789"`, "a", "A"), invalid("metrics.0.unit"))
	expect(t, field(`,"max":0`, "a", "A"), invalid("metrics.0.max"))
	expect(t, field(`,"ttl":-1`, "a", "A"), invalid("metrics.0.ttl"))
	expect(t, field(`,"updatedAt":"soon"`, "a", "A"), invalid("metrics.0.updatedAt"))
}

func TestWrongTypesAreReportedByPath(t *testing.T) {
	expect(t, file(`1`), invalid("metrics.0"))
	expect(t, file(`{"id":1,"title":"A","value":1}`), invalid("metrics.0.id"))
	expect(t, file(`{"id":"a","title":null,"value":1}`), invalid("metrics.0.title"))
	expect(t, file(`{"id":"a","title":"A","value":true}`), invalid("metrics.0.value"))
	expect(t, file(`{"id":"a","title":"A","value":1,"max":"5"}`), invalid("metrics.0.max"))
	expect(t, file(`{"id":"a","title":"A","value":1,"unit":5}`), invalid("metrics.0.unit"))
	expect(t, file(`{"id":"a","title":"A","value":1,"updatedAt":5}`), invalid("metrics.0.updatedAt"))
	expect(t, file(`{"id":"a","title":"A","value":1,"ttl":1.5}`), invalid("metrics.0.ttl"))
	expect(t, `{"schemaVersion":1,"metrics":{}}`, invalid("metrics"))
	expect(t, `{"SchemaVersion":1,"metrics":[]}`, invalid("schemaVersion"))
	metric := must(t, file(`{"id":"a","title":"A","value":1,"level":null,"max":null,"ttl":null}`))[0]
	if metric.Level != Normal || metric.Max != nil || metric.TTL != nil {
		t.Errorf("nulls %+v", metric)
	}
}

func TestByteOrderMarksFromWindowsEditors(t *testing.T) {
	text := file(`{"id":"a","title":"Очередь","value":1}`)
	if got := must(t, "\ufeff"+text)[0].Title; got != "Очередь" {
		t.Error(got)
	}
	for _, big := range []bool{false, true} {
		var data bytes.Buffer
		for _, unit := range utf16.Encode([]rune("\ufeff" + text)) {
			low, high := byte(unit), byte(unit>>8)
			if big {
				low, high = high, low
			}
			data.Write([]byte{low, high})
		}
		list, failure := Parse(data.Bytes())
		if failure != nil || list[0].Title != "Очередь" {
			t.Errorf("utf16 big=%v: %v", big, failure)
		}
	}
}

func TestTitleLengthCountsCharactersLikeMacOS(t *testing.T) {
	for _, character := range []string{"ё", "е\u0301", "👩‍💻", "👍🏽", "🇰🇿", "猫"} {
		must(t, file(`{"id":"a","title":"`+strings.Repeat(character, 40)+`","value":1}`))
		expect(t, file(`{"id":"a","title":"`+strings.Repeat(character, 41)+`","value":1}`), invalid("metrics.0.title"))
	}
}

func TestLimits(t *testing.T) {
	expect(t, strings.Repeat(" ", MaxFileBytes+1), FileError{Code: TooLarge})
	var many []string
	for i := range 21 {
		many = append(many, `{"id":"m`+strconv.Itoa(i)+`","title":"M","value":1}`)
	}
	expect(t, file(strings.Join(many, ",")), FileError{Code: TooManyMetrics})
	expect(t, file(`{"id":"a","title":"A","value":1},{"id":"a","title":"B","value":2}`),
		FileError{Code: DuplicateID, Detail: "a"})
}

func TestStalenessByTTL(t *testing.T) {
	metric := Metric{ID: "a", Title: "A", Value: NumberValue(1), UpdatedAt: time.Unix(1000, 0), TTL: pointer(60)}
	if metric.IsStale(time.Unix(1060, 0)) || !metric.IsStale(time.Unix(1061, 0)) {
		t.Error("ttl boundary")
	}
	future := time.Unix(1<<40, 0)
	noTTL := metric
	noTTL.TTL = nil
	noDate := metric
	noDate.UpdatedAt = time.Time{}
	if noTTL.IsStale(future) || noDate.IsStale(future) {
		t.Error("stale without ttl or date")
	}
}

func TestLoadFractionBounds(t *testing.T) {
	fraction := func(value float64, limit *float64) (float64, bool) {
		return Metric{Value: NumberValue(value), Max: limit}.LoadFraction()
	}
	if got, _ := fraction(150, pointer(100.0)); got != 1 {
		t.Error("over")
	}
	if got, _ := fraction(-5, pointer(100.0)); got != 0 {
		t.Error("under")
	}
	if _, ok := fraction(5, nil); ok {
		t.Error("no max")
	}
	if _, ok := fraction(5, pointer(0.0)); ok {
		t.Error("zero max")
	}
}

func TestDisplayValueFormatting(t *testing.T) {
	cases := []struct {
		value    Value
		unit     string
		language string
		want     string
	}{
		{NumberValue(42), "%", "en_US", "42%"},
		{NumberValue(3.14159), "GB", "en_US", "3.14 GB"},
		{NumberValue(3.5), "", "ru_RU", "3,5"},
		{TextValue("fine"), "", "en_US", "fine"},
		{NumberValue(21), "°C", "en_US", "21°C"},
		{NumberValue(-1234567.5), "", "en_US", "-1,234,567.5"},
		{NumberValue(1234), "", "ru", "1\u00a0234"},
		{NumberValue(1234), "", "es", "1234"},
		{NumberValue(12345), "", "es", "12.345"},
		{NumberValue(1234), "", "zh-Hans", "1,234"},
	}
	for _, test := range cases {
		got := Metric{Value: test.value, Unit: test.unit}.DisplayValue(test.language)
		if got != test.want {
			t.Errorf("got %q, want %q", got, test.want)
		}
	}
}

func metric(id string) Metric { return Metric{ID: id, Title: id, Value: NumberValue(1)} }

func TestAggregationMergesSortsAndReportsDuplicates(t *testing.T) {
	snapshot := Merge([]FileEntry{
		{Name: "b.json", Metrics: []Metric{metric("x"), metric("z")}},
		{Name: "a.json", Metrics: []Metric{metric("x"), metric("y")}},
		{Name: "c.json", Error: &FileError{Code: InvalidJSON}},
	})
	var ids []string
	for _, m := range snapshot.Metrics {
		ids = append(ids, m.ID)
	}
	if !slices.Equal(ids, []string{"x", "y", "z"}) {
		t.Error(ids)
	}
	duplicate := Issue{File: "b.json", Error: FileError{Code: DuplicateID, Detail: "x"}}
	broken := Issue{File: "c.json", Error: FileError{Code: InvalidJSON}}
	if !slices.Contains(snapshot.Issues, duplicate) || !slices.Contains(snapshot.Issues, broken) {
		t.Error(snapshot.Issues)
	}
}

func TestAggregationEnforcesGlobalLimit(t *testing.T) {
	var first, second []Metric
	for i := range 15 {
		first = append(first, metric("a"+strconv.Itoa(i)))
		second = append(second, metric("b"+strconv.Itoa(i)))
	}
	snapshot := Merge([]FileEntry{{Name: "1.json", Metrics: first}, {Name: "2.json", Metrics: second}})
	want := []Issue{{File: "2.json", Error: FileError{Code: TooManyMetrics}}}
	if len(snapshot.Metrics) != MaxMetrics || !slices.Equal(snapshot.Issues, want) {
		t.Error(len(snapshot.Metrics), snapshot.Issues)
	}
}

func TestErrorTextNamesTheCode(t *testing.T) {
	if got := (FileError{Code: TooLarge}).Error(); got != "too-large" {
		t.Error(got)
	}
	if got := invalid("x").Error(); got != "invalid-field: x" {
		t.Error(got)
	}
}

func TestRepositoryExampleFormatIsAccepted(t *testing.T) {
	document, err := os.ReadFile("../../../docs/metrics-format.md")
	if err != nil {
		t.Fatal(err)
	}
	_, after, found := strings.Cut(strings.ReplaceAll(string(document), "\r\n", "\n"), "```json\n")
	example, _, closed := strings.Cut(after, "```")
	if !found || !closed {
		t.Fatal("no example in docs/metrics-format.md")
	}
	if list := must(t, example); list[0].ID != "claude-limit" {
		t.Error(list)
	}
}

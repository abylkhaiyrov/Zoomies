package metrics

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"math"
	"strconv"
	"time"
	"unicode/utf16"
)

type ErrorCode string

const (
	TooLarge          ErrorCode = "too-large"
	Unreadable        ErrorCode = "unreadable"
	InvalidJSON       ErrorCode = "invalid-json"
	UnsupportedSchema ErrorCode = "unsupported-schema"
	InvalidField      ErrorCode = "invalid-field"
	TooManyMetrics    ErrorCode = "too-many-metrics"
	DuplicateID       ErrorCode = "duplicate-id"
)

type FileError struct {
	Code   ErrorCode
	Detail string
}

func (e FileError) Error() string {
	if e.Detail == "" {
		return string(e.Code)
	}
	return string(e.Code) + ": " + e.Detail
}

func fieldError(path string) *FileError { return &FileError{Code: InvalidField, Detail: path} }

type object = map[string]json.RawMessage

func Parse(data []byte) ([]Metric, *FileError) {
	if len(data) > MaxFileBytes {
		return nil, &FileError{Code: TooLarge}
	}
	data = decodeText(data)
	if !json.Valid(data) {
		return nil, &FileError{Code: InvalidJSON}
	}
	root, ok := asObject(data)
	if !ok {
		return nil, fieldError("$")
	}
	version, ok := asInt(root["schemaVersion"])
	if !ok {
		return nil, fieldError("schemaVersion")
	}
	if version != SupportedSchemaVersion {
		return nil, &FileError{Code: UnsupportedSchema, Detail: strconv.Itoa(version)}
	}
	var entries []json.RawMessage
	if isMissing(root["metrics"]) || json.Unmarshal(root["metrics"], &entries) != nil {
		return nil, fieldError("metrics")
	}
	decoded := make([]rawMetric, len(entries))
	for index, entry := range entries {
		metric, failure := decodeMetric(entry, "metrics."+strconv.Itoa(index))
		if failure != nil {
			return nil, failure
		}
		decoded[index] = metric
	}
	if len(decoded) > MaxMetrics {
		return nil, &FileError{Code: TooManyMetrics}
	}
	return validate(decoded)
}

type rawMetric struct {
	metric    Metric
	updatedAt *string
}

func decodeMetric(data json.RawMessage, path string) (rawMetric, *FileError) {
	var result rawMetric
	fields, ok := asObject(data)
	if !ok {
		return result, fieldError(path)
	}
	required := func(key string) (string, *FileError) {
		text, ok := asString(fields[key])
		if !ok {
			return "", fieldError(path + "." + key)
		}
		return text, nil
	}
	var failure *FileError
	if result.metric.ID, failure = required("id"); failure != nil {
		return result, failure
	}
	if result.metric.Title, failure = required("title"); failure != nil {
		return result, failure
	}
	if text, ok := asString(fields["value"]); ok {
		result.metric.Value = TextValue(text)
	} else if number, ok := asNumber(fields["value"]); ok {
		result.metric.Value = NumberValue(number)
	} else {
		return result, fieldError(path + ".value")
	}
	if raw := fields["max"]; !isMissing(raw) {
		number, ok := asNumber(raw)
		if !ok {
			return result, fieldError(path + ".max")
		}
		result.metric.Max = &number
	}
	if raw := fields["unit"]; !isMissing(raw) {
		if result.metric.Unit, ok = asString(raw); !ok {
			return result, fieldError(path + ".unit")
		}
	}
	result.metric.Level = Normal
	if raw := fields["level"]; !isMissing(raw) {
		text, ok := asString(raw)
		level := Level(text)
		if !ok || level != Normal && level != Warning && level != Critical {
			return result, fieldError(path + ".level")
		}
		result.metric.Level = level
	}
	if raw := fields["updatedAt"]; !isMissing(raw) {
		text, ok := asString(raw)
		if !ok {
			return result, fieldError(path + ".updatedAt")
		}
		result.updatedAt = &text
	}
	if raw := fields["ttl"]; !isMissing(raw) {
		number, ok := asInt(raw)
		if !ok {
			return result, fieldError(path + ".ttl")
		}
		result.metric.TTL = &number
	}
	return result, nil
}

func validate(decoded []rawMetric) ([]Metric, *FileError) {
	seen := map[string]bool{}
	result := make([]Metric, 0, len(decoded))
	for index, raw := range decoded {
		metric := raw.metric
		path := "metrics." + strconv.Itoa(index) + "."
		if !IsValidID(metric.ID) {
			return nil, fieldError(path + "id")
		}
		if seen[metric.ID] {
			return nil, &FileError{Code: DuplicateID, Detail: metric.ID}
		}
		seen[metric.ID] = true
		if metric.Title == "" || characterCount(metric.Title) > MaxTitleLength {
			return nil, fieldError(path + "title")
		}
		if characterCount(metric.Unit) > MaxUnitLength {
			return nil, fieldError(path + "unit")
		}
		if metric.Max != nil && *metric.Max <= 0 {
			return nil, fieldError(path + "max")
		}
		if metric.TTL != nil && *metric.TTL < 0 {
			return nil, fieldError(path + "ttl")
		}
		if raw.updatedAt != nil {
			date, ok := ParseDate(*raw.updatedAt)
			if !ok {
				return nil, fieldError(path + "updatedAt")
			}
			metric.UpdatedAt = date
		}
		result = append(result, metric)
	}
	return result, nil
}

func ParseDate(text string) (time.Time, bool) {
	date, err := time.Parse(time.RFC3339, text)
	return date, err == nil
}

func decodeText(data []byte) []byte {
	if rest, found := bytes.CutPrefix(data, []byte{0xEF, 0xBB, 0xBF}); found {
		return rest
	}
	var order binary.ByteOrder
	switch {
	case bytes.HasPrefix(data, []byte{0xFF, 0xFE}):
		order = binary.LittleEndian
	case bytes.HasPrefix(data, []byte{0xFE, 0xFF}):
		order = binary.BigEndian
	default:
		return data
	}
	units := make([]uint16, (len(data)-2)/2)
	for i := range units {
		units[i] = order.Uint16(data[2+2*i:])
	}
	return []byte(string(utf16.Decode(units)))
}

func isMissing(data json.RawMessage) bool {
	return len(data) == 0 || string(bytes.TrimSpace(data)) == "null"
}

func asObject(data json.RawMessage) (object, bool) {
	var result object
	if isMissing(data) || json.Unmarshal(data, &result) != nil {
		return nil, false
	}
	return result, true
}

func asString(data json.RawMessage) (string, bool) {
	var result string
	if isMissing(data) || json.Unmarshal(data, &result) != nil {
		return "", false
	}
	return result, true
}

func asNumber(data json.RawMessage) (float64, bool) {
	var result float64
	if isMissing(data) || json.Unmarshal(data, &result) != nil {
		return 0, false
	}
	return result, true
}

func asInt(data json.RawMessage) (int, bool) {
	number, ok := asNumber(data)
	if !ok || number != math.Trunc(number) || math.Abs(number) > math.MaxInt32 {
		return 0, false
	}
	return int(number), true
}

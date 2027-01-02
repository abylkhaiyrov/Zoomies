package metrics

import (
	"math"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/tempo"
)

const (
	MaxFileBytes           = 64 * 1024
	MaxMetrics             = 20
	MaxIDLength            = 32
	MaxTitleLength         = 40
	MaxUnitLength          = 8
	SupportedSchemaVersion = 1
)

type Level string

const (
	Normal   Level = "normal"
	Warning  Level = "warning"
	Critical Level = "critical"
)

type Value struct {
	Number   float64
	Text     string
	IsNumber bool
}

func NumberValue(number float64) Value { return Value{Number: number, IsNumber: true} }

func TextValue(text string) Value { return Value{Text: text} }

type Metric struct {
	ID        string
	Title     string
	Value     Value
	Max       *float64
	Unit      string
	Level     Level
	UpdatedAt time.Time
	TTL       *int
}

func (m Metric) IsStale(now time.Time) bool {
	if m.UpdatedAt.IsZero() || m.TTL == nil {
		return false
	}
	return now.After(m.UpdatedAt.Add(time.Duration(*m.TTL) * time.Second))
}

func (m Metric) LoadFraction() (float64, bool) {
	if !m.Value.IsNumber || m.Max == nil || *m.Max <= 0 {
		return 0, false
	}
	return tempo.ClampUnit(m.Value.Number / *m.Max), true
}

func (m Metric) DisplayValue(language string) string {
	text := m.Value.Text
	if m.Value.IsNumber {
		text = formatNumber(m.Value.Number, language)
	}
	if m.Unit == "" {
		return text
	}
	if strings.HasPrefix(m.Unit, "%") || strings.HasPrefix(m.Unit, "°") {
		return text + m.Unit
	}
	return text + " " + m.Unit
}

type numberStyle struct {
	decimal         string
	group           string
	minimumGrouping int
}

func styleFor(language string) numberStyle {
	switch {
	case strings.HasPrefix(language, "ru"):
		return numberStyle{decimal: ",", group: "\u00a0", minimumGrouping: 4}
	case strings.HasPrefix(language, "es"):
		return numberStyle{decimal: ",", group: ".", minimumGrouping: 5}
	default:
		return numberStyle{decimal: ".", group: ",", minimumGrouping: 4}
	}
}

func formatNumber(number float64, language string) string {
	style := styleFor(language)
	text := strconv.FormatFloat(math.Abs(number), 'f', 2, 64)
	whole, fraction, _ := strings.Cut(text, ".")
	fraction = strings.TrimRight(fraction, "0")
	if len(whole) >= style.minimumGrouping {
		var groups []string
		for len(whole) > 3 {
			groups = append(groups, whole[len(whole)-3:])
			whole = whole[:len(whole)-3]
		}
		groups = append(groups, whole)
		slices.Reverse(groups)
		whole = strings.Join(groups, style.group)
	}
	if fraction != "" {
		whole += style.decimal + fraction
	}
	if math.Signbit(number) {
		return "-" + whole
	}
	return whole
}

func IsValidID(id string) bool {
	if id == "" || len(id) > MaxIDLength {
		return false
	}
	for _, b := range []byte(id) {
		if !(b >= 'a' && b <= 'z' || b >= '0' && b <= '9' || b == '-') {
			return false
		}
	}
	return true
}

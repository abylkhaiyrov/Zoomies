package metrics

import "unicode"

const zeroWidthJoiner = '\u200d'

func characterCount(text string) int {
	count := 0
	joined := false
	pendingRegional := false
	previous := rune(0)
	for _, r := range text {
		regional := r >= 0x1F1E6 && r <= 0x1F1FF
		switch {
		case previous == '\r' && r == '\n':
		case r == zeroWidthJoiner:
		case joined:
		case unicode.In(r, unicode.Mn, unicode.Me, unicode.Mc):
		case r >= 0x1F3FB && r <= 0x1F3FF:
		case r >= 0xE0020 && r <= 0xE007F:
		case regional && pendingRegional:
		default:
			count++
		}
		pendingRegional = regional && !pendingRegional
		joined = r == zeroWidthJoiner
		previous = r
	}
	return count
}

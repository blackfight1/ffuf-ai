package ffuf

import (
	"crypto/md5"
	"fmt"
	"regexp"
	"strings"
)

var (
	longTokenPattern = regexp.MustCompile(`[A-Fa-f0-9]{8,}|[0-9]{3,}`)
	spacePattern     = regexp.MustCompile(`\s+`)
)

type SmartFilter struct {
	Baselines       []SmartBaseline
	LengthMin       int64
	LengthMax       int64
	WordsMin        int64
	WordsMax        int64
	LinesMin        int64
	LinesMax        int64
	PrimaryStatus   int64
	SimilarityFloor float64
}

type SmartBaseline struct {
	Status      int64
	Length      int64
	Words       int64
	Lines       int64
	Body        string
	Fingerprint string
}

func NewSmartFilter(samples []SmartBaseline) *SmartFilter {
	if len(samples) == 0 {
		return nil
	}
	sf := &SmartFilter{
		Baselines:       samples,
		LengthMin:       samples[0].Length,
		LengthMax:       samples[0].Length,
		WordsMin:        samples[0].Words,
		WordsMax:        samples[0].Words,
		LinesMin:        samples[0].Lines,
		LinesMax:        samples[0].Lines,
		PrimaryStatus:   samples[0].Status,
		SimilarityFloor: 0.88,
	}
	statusCount := map[int64]int{}
	for _, sample := range samples {
		statusCount[sample.Status]++
		if statusCount[sample.Status] > statusCount[sf.PrimaryStatus] {
			sf.PrimaryStatus = sample.Status
		}
		if sample.Length < sf.LengthMin {
			sf.LengthMin = sample.Length
		}
		if sample.Length > sf.LengthMax {
			sf.LengthMax = sample.Length
		}
		if sample.Words < sf.WordsMin {
			sf.WordsMin = sample.Words
		}
		if sample.Words > sf.WordsMax {
			sf.WordsMax = sample.Words
		}
		if sample.Lines < sf.LinesMin {
			sf.LinesMin = sample.Lines
		}
		if sample.Lines > sf.LinesMax {
			sf.LinesMax = sample.Lines
		}
	}
	sf.expandRanges()
	return sf
}

func (sf *SmartFilter) expandRanges() {
	sf.LengthMin = max64(0, sf.LengthMin-max64(32, sf.LengthMin/10))
	sf.LengthMax = sf.LengthMax + max64(32, sf.LengthMax/10)
	sf.WordsMin = max64(0, sf.WordsMin-max64(4, sf.WordsMin/10))
	sf.WordsMax = sf.WordsMax + max64(4, sf.WordsMax/10)
	sf.LinesMin = max64(0, sf.LinesMin-max64(2, sf.LinesMin/10))
	sf.LinesMax = sf.LinesMax + max64(2, sf.LinesMax/10)
}

func (sf *SmartFilter) IsNoise(resp Response) bool {
	if sf == nil || len(sf.Baselines) == 0 {
		return false
	}
	if resp.StatusCode != sf.PrimaryStatus {
		return false
	}
	body := normalizeSmartResponse(resp)
	bodyLength, bodyWords, bodyLines := smartBodyMetrics(body)
	if bodyLength < sf.LengthMin || bodyLength > sf.LengthMax {
		return false
	}
	if bodyWords < sf.WordsMin || bodyWords > sf.WordsMax {
		return false
	}
	if bodyLines < sf.LinesMin || bodyLines > sf.LinesMax {
		return false
	}
	if len(resp.Data) == 0 {
		return true
	}
	fingerprint := smartFingerprint(body)
	for _, baseline := range sf.Baselines {
		if baseline.Status != resp.StatusCode {
			continue
		}
		if baseline.Fingerprint == fingerprint && fingerprint != "" {
			return true
		}
		if smartSimilarity(body, baseline.Body) >= sf.SimilarityFloor {
			return true
		}
	}
	return false
}

func normalizeSmartResponse(resp Response) string {
	body := string(resp.Data)
	for _, value := range resp.Request.Input {
		if len(value) == 0 {
			continue
		}
		body = strings.ReplaceAll(body, string(value), "fuzz")
	}
	return normalizeSmartBody(body, "")
}

func buildSmartBaseline(resp Response, placeholder string) SmartBaseline {
	body := normalizeSmartBody(string(resp.Data), placeholder)
	bodyLength, bodyWords, bodyLines := smartBodyMetrics(body)
	return SmartBaseline{
		Status:      resp.StatusCode,
		Length:      bodyLength,
		Words:       bodyWords,
		Lines:       bodyLines,
		Body:        body,
		Fingerprint: smartFingerprint(body),
	}
}

func normalizeSmartBody(body string, placeholder string) string {
	normalized := strings.ToLower(body)
	if placeholder != "" {
		normalized = strings.ReplaceAll(normalized, strings.ToLower(placeholder), "fuzz")
	}
	normalized = longTokenPattern.ReplaceAllString(normalized, "0")
	normalized = spacePattern.ReplaceAllString(normalized, " ")
	normalized = strings.TrimSpace(normalized)
	if len(normalized) > 2048 {
		normalized = normalized[:2048]
	}
	return normalized
}

func smartFingerprint(body string) string {
	if body == "" {
		return ""
	}
	return fmt.Sprintf("%x", md5.Sum([]byte(body)))
}

func smartBodyMetrics(body string) (int64, int64, int64) {
	if body == "" {
		return 0, 0, 0
	}
	lines := int64(strings.Count(body, "\n") + 1)
	words := int64(len(strings.Fields(body)))
	return int64(len(body)), words, lines
}

func smartSimilarity(a string, b string) float64 {
	if a == "" || b == "" {
		return 0
	}
	atokens := strings.Fields(a)
	btokens := strings.Fields(b)
	if len(atokens) == 0 || len(btokens) == 0 {
		if a == b {
			return 1
		}
		return 0
	}
	seen := map[string]bool{}
	intersection := 0
	union := 0
	for _, token := range atokens {
		if !seen["a:"+token] {
			seen["a:"+token] = true
			union++
		}
	}
	for _, token := range btokens {
		if seen["a:"+token] {
			intersection++
			delete(seen, "a:"+token)
			seen["m:"+token] = true
			continue
		}
		if !seen["b:"+token] {
			seen["b:"+token] = true
			union++
		}
	}
	if union == 0 {
		return 0
	}
	return float64(intersection) / float64(union)
}

func max64(a int64, b int64) int64 {
	if a > b {
		return a
	}
	return b
}

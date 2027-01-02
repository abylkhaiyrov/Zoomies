package metrics

import (
	"slices"
	"strings"
)

type FileEntry struct {
	Name    string
	Metrics []Metric
	Error   *FileError
}

type Issue struct {
	File  string
	Error FileError
}

type Snapshot struct {
	Metrics []Metric
	Issues  []Issue
}

func Merge(entries []FileEntry) Snapshot {
	sorted := slices.SortedFunc(slices.Values(entries), func(a, b FileEntry) int {
		return strings.Compare(a.Name, b.Name)
	})
	var snapshot Snapshot
	seen := map[string]bool{}
	overflowed := map[string]bool{}
	for _, entry := range sorted {
		if entry.Error != nil {
			snapshot.Issues = append(snapshot.Issues, Issue{File: entry.Name, Error: *entry.Error})
		}
		for _, metric := range entry.Metrics {
			if seen[metric.ID] {
				failure := FileError{Code: DuplicateID, Detail: metric.ID}
				snapshot.Issues = append(snapshot.Issues, Issue{File: entry.Name, Error: failure})
				continue
			}
			seen[metric.ID] = true
			if len(snapshot.Metrics) >= MaxMetrics {
				if !overflowed[entry.Name] {
					overflowed[entry.Name] = true
					failure := FileError{Code: TooManyMetrics}
					snapshot.Issues = append(snapshot.Issues, Issue{File: entry.Name, Error: failure})
				}
				continue
			}
			snapshot.Metrics = append(snapshot.Metrics, metric)
		}
	}
	return snapshot
}

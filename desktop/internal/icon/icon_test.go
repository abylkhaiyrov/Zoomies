package icon

import (
	"strings"
	"testing"
	"testing/fstest"

	"github.com/abylkhaiyrov/Zoomies/art/tray"
)

func TestFitUsesAGridWithoutResampling(t *testing.T) {
	cases := map[int][2]int{
		16: {16, 1}, 20: {16, 1}, 24: {24, 1}, 28: {24, 1}, 32: {32, 1},
		40: {32, 1}, 48: {24, 2}, 64: {32, 2}, 12: {16, 1},
	}
	for target, want := range cases {
		grid, scale := Fit(target)
		if grid != want[0] || scale != want[1] {
			t.Errorf("%d: %dx%d", target, grid, scale)
		}
	}
}

func TestRenderCentresTheGridInBGRA(t *testing.T) {
	grid, err := ParseGrid("#.\n..\n", 2)
	if err != nil {
		t.Fatal(err)
	}
	pixels := grid.Render(6, 2, 1, 2, 3)
	filled := 0
	for at := 0; at < len(pixels); at += 4 {
		if pixels[at+3] != 0 {
			filled++
		}
	}
	first := (1*6 + 1) * 4
	if filled != 4 || pixels[first] != 3 || pixels[first+1] != 2 || pixels[first+2] != 1 || pixels[first+3] != 0xFF {
		t.Error(filled, pixels[first:first+4])
	}
	if small := grid.Render(1, 1, 1, 2, 3); len(small) != 4 {
		t.Error("clipped render")
	}
}

func TestBadGridsAreRejected(t *testing.T) {
	for _, text := range []string{"#.\n", "#..\n..\n", "#x\n..\n"} {
		if _, err := ParseGrid(text, 2); err == nil {
			t.Errorf("accepted %q", text)
		}
	}
}

func TestLoadReportsMissingAndBrokenFiles(t *testing.T) {
	if _, err := Load(fstest.MapFS{}, "cat"); err == nil {
		t.Error("missing file accepted")
	}
	broken := fstest.MapFS{"cat/frame_0@16.txt": {Data: []byte("#")}}
	if _, err := Load(broken, "cat"); err == nil || !strings.Contains(err.Error(), "frame_0@16.txt") {
		t.Error(err)
	}
}

func drawn(g Grid, fromX, fromY int) int {
	count := 0
	for y := fromY; y < g.Size; y++ {
		for x := fromX; x < g.Size; x++ {
			if g.Cells[y*g.Size+x] {
				count++
			}
		}
	}
	return count
}

func TestTheCatHasEveryFrameWithFrontLegsAndEars(t *testing.T) {
	sets, err := Load(tray.Files, "cat")
	if err != nil {
		t.Fatal(err)
	}
	for size, set := range sets {
		if len(set.Run) != RunFrames || len(set.Idle) != IdleFrames {
			t.Fatal(size, len(set.Run), len(set.Idle))
		}
		for index, frame := range set.Run {
			if drawn(frame, size*9/16, size*12/16) < 2 {
				t.Errorf("%dpx frame %d: front legs are not visible", size, index)
			}
			ears := topRow(frame, size/2)
			if runs(frame, ears, size/2) != 2 {
				t.Errorf("%dpx frame %d: expected two ear tips", size, index)
			}
		}
	}
}

func topRow(g Grid, fromX int) int {
	for y := range g.Size {
		for x := fromX; x < g.Size; x++ {
			if g.Cells[y*g.Size+x] {
				return y
			}
		}
	}
	return 0
}

func runs(g Grid, y, fromX int) int {
	count := 0
	inside := false
	for x := fromX; x < g.Size; x++ {
		filled := g.Cells[y*g.Size+x]
		if filled && !inside {
			count++
		}
		inside = filled
	}
	return count
}

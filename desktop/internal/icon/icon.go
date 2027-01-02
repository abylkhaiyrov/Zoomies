package icon

import (
	"errors"
	"fmt"
	"io/fs"
	"path"
	"strings"
)

var GridSizes = []int{16, 24, 32}

const (
	RunFrames  = 8
	IdleFrames = 2
)

type Grid struct {
	Size  int
	Cells []bool
}

type Set struct {
	Run  []Grid
	Idle []Grid
}

func ParseGrid(text string, size int) (Grid, error) {
	rows := strings.Fields(text)
	if len(rows) != size {
		return Grid{}, fmt.Errorf("expected %d rows, found %d", size, len(rows))
	}
	grid := Grid{Size: size, Cells: make([]bool, size*size)}
	for y, row := range rows {
		if len(row) != size || strings.Trim(row, "#.") != "" {
			return Grid{}, errors.New("rows must be square strings of # and .")
		}
		for x := range size {
			grid.Cells[y*size+x] = row[x] == '#'
		}
	}
	return grid, nil
}

func Load(files fs.FS, folder string) (map[int]Set, error) {
	sets := map[int]Set{}
	for _, size := range GridSizes {
		var set Set
		for _, group := range []struct {
			prefix string
			count  int
			target *[]Grid
		}{{"frame", RunFrames, &set.Run}, {"idle", IdleFrames, &set.Idle}} {
			for index := range group.count {
				name := fmt.Sprintf("%s_%d@%d.txt", group.prefix, index, size)
				data, err := fs.ReadFile(files, path.Join(folder, name))
				if err != nil {
					return nil, err
				}
				grid, err := ParseGrid(string(data), size)
				if err != nil {
					return nil, fmt.Errorf("%s: %w", name, err)
				}
				*group.target = append(*group.target, grid)
			}
		}
		sets[size] = set
	}
	return sets, nil
}

func Fit(target int) (grid, scale int) {
	grid, scale = GridSizes[0], 1
	for _, size := range GridSizes {
		factor := target / size
		if factor < 1 {
			continue
		}
		covered, best := size*factor, grid*scale
		if covered > best || covered == best && size > grid {
			grid, scale = size, factor
		}
	}
	return grid, scale
}

func (g Grid) Render(target, scale int, red, green, blue byte) []byte {
	pixels := make([]byte, target*target*4)
	offset := (target - g.Size*scale) / 2
	for y := range g.Size * scale {
		for x := range g.Size * scale {
			if !g.Cells[(y/scale)*g.Size+x/scale] {
				continue
			}
			px, py := x+offset, y+offset
			if px < 0 || py < 0 || px >= target || py >= target {
				continue
			}
			at := (py*target + px) * 4
			pixels[at], pixels[at+1], pixels[at+2], pixels[at+3] = blue, green, red, 0xFF
		}
	}
	return pixels
}

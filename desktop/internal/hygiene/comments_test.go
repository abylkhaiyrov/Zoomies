package hygiene

import (
	"go/parser"
	"go/token"
	"io/fs"
	"path/filepath"
	"strings"
	"testing"
)

func TestGoFilesHaveNoCommentsExceptDirectives(t *testing.T) {
	files := token.NewFileSet()
	checked := 0
	for _, root := range []string{"../..", "../../../art/tray"} {
		err := filepath.WalkDir(root, func(path string, entry fs.DirEntry, err error) error {
			if err != nil || entry.IsDir() || filepath.Ext(path) != ".go" {
				return err
			}
			parsed, err := parser.ParseFile(files, path, nil, parser.ParseComments)
			if err != nil {
				return err
			}
			checked++
			for _, group := range parsed.Comments {
				for _, comment := range group.List {
					if !strings.HasPrefix(comment.Text, "//go:") {
						t.Errorf("%s: %s", files.Position(comment.Pos()), comment.Text)
					}
				}
			}
			return nil
		})
		if err != nil {
			t.Fatal(err)
		}
	}
	if checked == 0 {
		t.Fatal("no Go files found")
	}
}

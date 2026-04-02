package output

import (
	"encoding/json"
	"os"
	"strings"
	"testing"

	"github.com/ffuf/ffuf/v2/pkg/ffuf"
)

func TestAuditLogger(t *testing.T) {
	file, _ := os.CreateTemp("", "prefix")
	filename := file.Name()
	file.Close()
	audit, err := NewAuditLogger(filename)

	if err != nil {
		t.Errorf("Error creating audit logger: %s", err)
	}

	if audit == nil {
		t.Errorf("Audit was nil, expected non-nil")
	}
	firstAudit := audit

	err = os.Chmod(filename, 000)
	if err != nil {
		t.Errorf("Error executing Chmod: %s", err)
	}

	audit, err = NewAuditLogger(filename)

	if err == nil {
		t.Errorf("Error was nil, expected non-nil")
	}

	if audit != nil {
		t.Errorf("Audit was non-nil, expected nil")
	}

	err = os.Chmod(filename, 6550)
	if err != nil {
		t.Errorf("Error executing Chmod: %s", err)
	}
	firstAudit.Close()

	err = os.Remove(filename)
	if err != nil {
		t.Errorf("Error executing Remove: %s", err)
	}

}

func TestAuditLogWrite(t *testing.T) {
	headers := make(map[string]string)
	headers["foo"] = "bar"
	headers["baz"] = "wibble"
	headers["Content-Type"] = "application/json"

	data := "{\"quote\":\"I'll still be here tomorrow to high five you yesterday, my friend. Peace.\"}"

	req := ffuf.Request{Method: "POST", Url: "http://example.com/aaaa", Headers: headers, Data: []byte(data)}
	config := ffuf.Config{Method: "POST", Url: "http://example.com/aaaa", Headers: headers, Data: data}

	file, _ := os.CreateTemp("", "prefix")
	filename := file.Name()
	file.Close()
	audit, err := NewAuditLogger(filename)

	if err != nil {
		t.Errorf("Error creating audit logger: %s", err)
	}

	if audit == nil {
		t.Errorf("Audit was nil, expected non-nil")
	}

	// test attempting to log a bung object and erroring
	type A struct{ A *A } // cyclic struct to break JSON Marshalling
	a := A{}
	a.A = &a

	err = audit.Write(a)
	if err == nil {
		t.Errorf("Error was nil, expected non-nil")
	}

	// test writing the config and request objects
	err = audit.Write(config)
	if err != nil {
		t.Errorf("Error was not nil, expected nil")
	}

	err = audit.Write(req)
	if err != nil {
		t.Errorf("Error was not nil, expected nil")
	}

	audit.Close()

	// re-read and check the audit log
	f, err := os.ReadFile(filename)
	if err != nil {
		t.Errorf("Error reading audit log: %s", err)
	}

	lines := strings.Split(strings.TrimSpace(string(f)), "\n")
	if len(lines) != 2 {
		t.Fatalf("Expected 2 audit lines, got %d", len(lines))
	}

	var configLine map[string]interface{}
	if err := json.Unmarshal([]byte(lines[0]), &configLine); err != nil {
		t.Fatalf("First audit line was not valid JSON: %s", err)
	}
	if configLine["Type"] != "ffuf.Config" {
		t.Fatalf("Unexpected first audit type: %v", configLine["Type"])
	}

	var requestLine map[string]interface{}
	if err := json.Unmarshal([]byte(lines[1]), &requestLine); err != nil {
		t.Fatalf("Second audit line was not valid JSON: %s", err)
	}
	if requestLine["Type"] != "ffuf.Request" {
		t.Fatalf("Unexpected second audit type: %v", requestLine["Type"])
	}

	// writing to a closed audit log should fail
	err = audit.Write(config)
	if err == nil {
		t.Errorf("Error was nil, expected non-nil")
	}
}

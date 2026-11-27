package problem

import (
	"encoding/json"
	"net/http"
	"strconv"
)

// Detail is intentionally small and stable so clients can act on a problem
// without receiving internal errors or upstream response bodies.
type Detail struct {
	Type   string `json:"type"`
	Title  string `json:"title"`
	Status int    `json:"status"`
	Detail string `json:"detail,omitempty"`
}

type Writer struct{}

func NewWriter() *Writer { return &Writer{} }

func (w *Writer) Write(response http.ResponseWriter, status int, title, detail string) {
	response.Header().Set("Content-Type", "application/problem+json")
	response.WriteHeader(status)
	_ = json.NewEncoder(response).Encode(Detail{
		Type:   "https://httpstatuses.com/" + strconv.Itoa(status),
		Title:  title,
		Status: status,
		Detail: detail,
	})
}

func (w *Writer) NotFound(response http.ResponseWriter) {
	w.Write(response, http.StatusNotFound, "Not Found", "the requested route does not exist")
}

func (w *Writer) MethodNotAllowed(response http.ResponseWriter, method string) {
	response.Header().Set("Allow", http.MethodGet+", "+http.MethodHead)
	w.Write(response, http.StatusMethodNotAllowed, "Method Not Allowed", "method "+method+" is not supported")
}

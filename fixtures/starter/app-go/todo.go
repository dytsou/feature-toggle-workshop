package main

type checkpointTodo struct {
	message string
}

func (e checkpointTodo) Error() string { return e.message }

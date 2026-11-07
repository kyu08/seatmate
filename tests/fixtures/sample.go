package sample

import "fmt"

// Calculator adds and subtracts numbers.
type Calculator struct {
	total int
}

// Add adds n to the running total.
func (c *Calculator) Add(n int) int {
	c.total += n
	return c.total
}

// Sub subtracts n from the running total.
func (c *Calculator) Sub(n int) int {
	c.total -= n
	return c.total
}

// Describe returns the running total as text.
func (c *Calculator) Describe() string {
	return fmt.Sprintf("total=%d", c.total)
}

func run() {
	c := &Calculator{}
	c.Add(3)
	c.Sub(1)
	fmt.Println(c.Describe())
}

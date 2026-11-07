package shop

import (
	"context"
	"sync"
)

// memoryUserRepository keeps users in memory. Used in tests.
type memoryUserRepository struct {
	mu     sync.Mutex
	users  map[string]*User
	nextID int64
}

func (r *memoryUserRepository) FindByEmail(ctx context.Context, email string) (*User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.users[email], nil
}

func (r *memoryUserRepository) Save(ctx context.Context, user *User) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.nextID++
	user.ID = r.nextID
	r.users[user.Email] = user
	return nil
}

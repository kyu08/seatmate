package shop

import (
	"context"
	"errors"
)

var ErrEmailTaken = errors.New("email is already registered")

// SignupUsecase registers a new user.
type SignupUsecase struct {
	users UserRepository
}

// Signup creates a user unless the email is already registered.
func (u *SignupUsecase) Signup(ctx context.Context, email, name string) (*User, error) {
	existing, err := u.users.FindByEmail(ctx, email)
	if err != nil {
		return nil, err
	}
	if existing != nil {
		return nil, ErrEmailTaken
	}

	user := &User{Email: email, Name: name}
	if err := u.users.Save(ctx, user); err != nil {
		return nil, err
	}
	return user, nil
}

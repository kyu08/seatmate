package shop

import (
	"context"
	"database/sql"
)

type User struct {
	ID    int64
	Email string
	Name  string
}

// UserRepository stores users.
type UserRepository interface {
	FindByEmail(ctx context.Context, email string) (*User, error)
	Save(ctx context.Context, user *User) error
}

type sqlUserRepository struct {
	db *sql.DB
}

func (r *sqlUserRepository) FindByEmail(ctx context.Context, email string) (*User, error) {
	row := r.db.QueryRowContext(ctx, "SELECT id, email, name FROM users WHERE email = ?", email)
	var u User
	if err := row.Scan(&u.ID, &u.Email, &u.Name); err == sql.ErrNoRows {
		return nil, nil
	} else if err != nil {
		return nil, err
	}
	return &u, nil
}

func (r *sqlUserRepository) Save(ctx context.Context, user *User) error {
	res, err := r.db.ExecContext(ctx, "INSERT INTO users (email, name) VALUES (?, ?)", user.Email, user.Name)
	if err != nil {
		return err
	}
	user.ID, err = res.LastInsertId()
	return err
}

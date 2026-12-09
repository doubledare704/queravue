package engine

import "context"

// CollectionSpec describes a collection or view in a document database.
type CollectionSpec struct {
	Name       string
	Type       ObjectType
	Capped     bool
	Validation *ValidationRule
}

// CollectionManager is implemented by Conns with CapCollectionManager.
type CollectionManager interface {
	ListCollections(ctx context.Context, database string) ([]CollectionSpec, error)
	CreateCollection(ctx context.Context, database, collection string, dryRun bool) (statement string, err error)
	DropCollection(ctx context.Context, database, collection string, dryRun bool) (statement string, err error)
}

package tasks

import "context"

const outputHistoryRuns = 200

type runOutputs struct{ runs *RunStore }

func (o runOutputs) OutputPaths(ctx context.Context, jobID string) ([]string, error) {
	runs, _, err := o.runs.ListRuns(ctx, RunFilter{JobID: jobID, Statuses: []Status{StatusSucceeded}, Limit: outputHistoryRuns})
	if err != nil {
		return nil, err
	}
	var paths []string
	for _, r := range runs {
		if r.Summary.OutputPath != "" {
			paths = append(paths, r.Summary.OutputPath)
		}
	}
	return paths, nil
}

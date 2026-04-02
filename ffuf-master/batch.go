package main

import (
	"bufio"
	"context"
	"fmt"
	"os"
	"strings"
	"sync"

	"github.com/ffuf/ffuf/v2/pkg/ffuf"
	"github.com/ffuf/ffuf/v2/pkg/output"
)

type batchTargetResult struct {
	err     error
	results []ffuf.Result
	target  string
}

func runBatch(baseOpts *ffuf.ConfigOptions) error {
	targets, err := readBatchTargets(baseOpts.Batch.TargetsFile)
	if err != nil {
		return err
	}
	if len(targets) == 0 {
		return fmt.Errorf("no usable targets found in %s", baseOpts.Batch.TargetsFile)
	}

	aggregateOpts := cloneConfigOptions(baseOpts)
	if aggregateOpts.HTTP.URL == "" {
		aggregateOpts.HTTP.URL = "TARGET/FUZZ"
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	aggregateConf, err := ffuf.ConfigFromOptions(aggregateOpts, ctx, cancel)
	if err != nil {
		return err
	}
	aggregateConf.Target = ""
	aggregateOutput := output.NewOutputProviderByName("stdout", aggregateConf)

	if baseOpts.Output.DebugLog != "" || baseOpts.Output.AuditLog != "" {
		aggregateOutput.Warning("Batch mode disables shared debug and audit logs for child jobs.")
	}
	aggregateOutput.Info(fmt.Sprintf("Starting batch run against %d target(s) with target concurrency %d", len(targets), baseOpts.Batch.TargetConcurrency))

	var wg sync.WaitGroup
	resultsChan := make(chan batchTargetResult, len(targets))
	limit := make(chan struct{}, baseOpts.Batch.TargetConcurrency)

	for _, target := range targets {
		wg.Add(1)
		go func(target string) {
			defer wg.Done()
			limit <- struct{}{}
			defer func() { <-limit }()
			resultsChan <- runBatchTarget(baseOpts, target)
		}(target)
	}

	go func() {
		wg.Wait()
		close(resultsChan)
	}()

	errs := ffuf.NewMultierror()
	allResults := make([]ffuf.Result, 0)
	for result := range resultsChan {
		if result.err != nil {
			errs.Add(fmt.Errorf("%s: %w", result.target, result.err))
			aggregateOutput.Warning(fmt.Sprintf("Target failed: %s", result.target))
			continue
		}
		aggregateOutput.Info(fmt.Sprintf("Completed target: %s (%d result(s))", result.target, len(result.results)))
		allResults = append(allResults, result.results...)
		for _, entry := range result.results {
			aggregateOutput.PrintResult(entry)
		}
	}

	aggregateOutput.SetCurrentResults(allResults)
	if aggregateConf.OutputFile != "" {
		if err := aggregateOutput.SaveFile(aggregateConf.OutputFile, aggregateConf.OutputFormat); err != nil {
			errs.Add(err)
		}
	}
	if !aggregateConf.Quiet {
		fmt.Fprintf(os.Stderr, "\n")
	}
	return errs.ErrorOrNil()
}

func runBatchTarget(baseOpts *ffuf.ConfigOptions, target string) batchTargetResult {
	opts := cloneConfigOptions(baseOpts)
	opts.Batch.TargetsFile = ""
	opts.General.Noninteractive = true
	opts.Output.OutputFile = ""
	opts.Output.DebugLog = ""
	opts.Output.AuditLog = ""
	opts.HTTP.URL = resolveBatchURL(baseOpts.HTTP.URL, target)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	conf, err := ffuf.ConfigFromOptions(opts, ctx, cancel)
	if err != nil {
		return batchTargetResult{err: err, target: target}
	}
	conf.Noninteractive = true
	conf.SuppressOutput = true
	conf.Target = target

	job, err := prepareJob(conf)
	if err != nil {
		if job != nil && job.AuditLogger != nil {
			job.AuditLogger.Close()
		}
		return batchTargetResult{err: err, target: target}
	}
	if job.AuditLogger != nil {
		defer job.AuditLogger.Close()
	}
	if err := SetupFilters(opts, conf); err != nil {
		return batchTargetResult{err: err, target: target}
	}

	job.Start()
	return batchTargetResult{
		results: job.Output.GetAllResults(),
		target:  target,
	}
}

func readBatchTargets(path string) ([]string, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()

	targets := make([]string, 0)
	seen := map[string]bool{}
	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		target := normalizeBatchTarget(line)
		if target == "" || seen[target] {
			continue
		}
		seen[target] = true
		targets = append(targets, target)
	}
	return targets, scanner.Err()
}

func normalizeBatchTarget(target string) string {
	normalized := strings.TrimSpace(target)
	if normalized == "" {
		return ""
	}
	if !strings.Contains(normalized, "://") {
		normalized = "http://" + normalized
	}
	return strings.TrimRight(normalized, "/")
}

func resolveBatchURL(template string, target string) string {
	if template == "" {
		return target + "/FUZZ"
	}
	return strings.ReplaceAll(template, "TARGET", target)
}

func cloneConfigOptions(src *ffuf.ConfigOptions) *ffuf.ConfigOptions {
	dst := *src
	dst.General.AutoCalibrationStrategies = append([]string{}, src.General.AutoCalibrationStrategies...)
	dst.General.AutoCalibrationStrings = append([]string{}, src.General.AutoCalibrationStrings...)
	dst.HTTP.Cookies = append([]string{}, src.HTTP.Cookies...)
	dst.HTTP.Headers = append([]string{}, src.HTTP.Headers...)
	dst.Input.Encoders = append([]string{}, src.Input.Encoders...)
	dst.Input.Inputcommands = append([]string{}, src.Input.Inputcommands...)
	dst.Input.Wordlists = append([]string{}, src.Input.Wordlists...)
	return &dst
}

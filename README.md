# rein-analytics-review

Review the product analytics of one pull request. A new or changed user flow must be measured. A deployed service with no product analytics is a bug. The review never changes code and never posts.

## Install

```sh
rein install -g github:rein-pdm/rein-analytics-review#v0.1.2
```

## Use

```
import { main as analyticsReview } from "analytics-review";
```

The rules and their severity are in [main.rein](main.rein).

## Check

```sh
rein check . && sh facts/test-analytics-facts.sh && sh test-flow.sh
```

## License

[PolyForm Shield 1.0.0](LICENSE).

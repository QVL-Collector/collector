package broker

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	amqp "github.com/rabbitmq/amqp091-go"

	"collector/libs/platform/logging"
)

const (
	DefaultPrefetch    = 10
	discardQueueSuffix = ".ecartes"
	discardedEvent     = "canal.message_ecarte"
)

type discardCause string

const (
	causeUnexpectedPublisher discardCause = "emetteur_inattendu"
	causeRejectedByHandler   discardCause = "refuse_par_le_traitement"
)

type Disposition int

const (
	Ack Disposition = iota
	Reject
)

type Delivery struct {
	MessageID   string
	UserID      string
	Redelivered bool
	Body        []byte
}

type Handler func(ctx context.Context, delivery Delivery) (Disposition, error)

type Consumer struct {
	Queue             string
	ExpectedPublisher string
	Prefetch          int
	Backoff           Backoff
	Logger            *slog.Logger
}

type closures struct {
	consumer  <-chan *amqp.Error
	publisher <-chan *amqp.Error
}

func (c Consumer) Worker(handle Handler) Worker {
	return func(ctx context.Context, conn *amqp.Connection) error {
		return c.consume(ctx, conn, handle, nil)
	}
}

func (c Consumer) WorkerWithPublisher(userID string, handlerFor func(*Publisher) Handler) Worker {
	return func(ctx context.Context, conn *amqp.Connection) error {
		publisher, err := OpenPublisher(conn, userID, DefaultConfirmTimeout)
		if err != nil {
			return err
		}
		defer publisher.Close()
		return c.consume(ctx, conn, handlerFor(publisher), publisher.Closed())
	}
}

func (c Consumer) consume(ctx context.Context, conn *amqp.Connection, handle Handler, publisherClosed <-chan *amqp.Error) error {
	channel, err := conn.Channel()
	if err != nil {
		return fmt.Errorf("ouverture du canal de consommation : %w", err)
	}
	defer func() { _ = channel.Close() }()
	closed := closures{consumer: channel.NotifyClose(make(chan *amqp.Error, 1)), publisher: publisherClosed}
	if err := channel.Qos(c.Prefetch, 0, false); err != nil {
		return fmt.Errorf("réglage du préchargement : %w", err)
	}
	deliveries, err := channel.Consume(c.Queue, "", false, false, false, false, nil)
	if err != nil {
		return fmt.Errorf("consommation de %s : %w", c.Queue, err)
	}
	return c.loop(ctx, handle, deliveries, closed)
}

func (c Consumer) loop(ctx context.Context, handle Handler, deliveries <-chan amqp.Delivery, closed closures) error {
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case reason := <-closed.consumer:
			return CloseReason(reason)
		case reason := <-closed.publisher:
			return publisherCloseReason(reason)
		case delivery, open := <-deliveries:
			if !open {
				return fmt.Errorf("%w : consommation de %s interrompue", ErrConnectionLost, c.Queue)
			}
			if err := c.process(ctx, handle, delivery, closed); err != nil {
				return err
			}
		}
	}
}

func (c Consumer) process(ctx context.Context, handle Handler, delivery amqp.Delivery, closed closures) error {
	ctx = deliveryContext(ctx, delivery)
	if delivery.UserId != c.ExpectedPublisher {
		return c.discard(ctx, delivery, causeUnexpectedPublisher)
	}
	received := Delivery{MessageID: delivery.MessageId, UserID: delivery.UserId, Redelivered: delivery.Redelivered, Body: delivery.Body}
	for attempt := 0; ; attempt++ {
		disposition, err := handle(ctx, received)
		if err == nil {
			return c.settle(ctx, delivery, disposition)
		}
		if IsFault(err) {
			return err
		}
		c.Logger.WarnContext(ctx, "échec transitoire, message conservé sans acquittement",
			slog.String("event", "canal.echec_transitoire"),
			slog.String("file", c.Queue),
			slog.String("message_id", delivery.MessageId),
			slog.Any("erreur", err),
		)
		recordRetried(ctx, c.Queue)
		if err := wait(ctx, closed, c.Backoff.Delay(attempt)); err != nil {
			return err
		}
	}
}

func deliveryContext(ctx context.Context, delivery amqp.Delivery) context.Context {
	traceParent, _ := delivery.Headers[logging.TraceParentHeader].(string)
	return logging.Resume(ctx, delivery.CorrelationId, traceParent)
}

func wait(ctx context.Context, closed closures, d time.Duration) error {
	timer := time.NewTimer(d)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case reason := <-closed.consumer:
		return CloseReason(reason)
	case reason := <-closed.publisher:
		return publisherCloseReason(reason)
	case <-timer.C:
		return nil
	}
}

func publisherCloseReason(reason *amqp.Error) error {
	return fmt.Errorf("canal de publication fermé : %w", CloseReason(reason))
}

func (c Consumer) settle(ctx context.Context, delivery amqp.Delivery, disposition Disposition) error {
	if disposition == Reject {
		return c.discard(ctx, delivery, causeRejectedByHandler)
	}
	if err := delivery.Ack(false); err != nil {
		return fmt.Errorf("acquittement de %s : %w", delivery.MessageId, err)
	}
	recordConsumed(ctx, c.Queue)
	return nil
}

func (c Consumer) discard(ctx context.Context, delivery amqp.Delivery, cause discardCause) error {
	if err := delivery.Nack(false, false); err != nil {
		return fmt.Errorf("mise à l'écart de %s : %w", delivery.MessageId, err)
	}
	recordDiscarded(ctx, c.Queue, cause)
	c.Logger.WarnContext(ctx, "message écarté",
		slog.String("event", discardedEvent),
		slog.String("file", c.Queue),
		slog.String("file_ecartes", c.discardQueue()),
		slog.String("message_id", delivery.MessageId),
		slog.String("emetteur", delivery.UserId),
		slog.String("motif", string(cause)),
		slog.Bool("relivre", delivery.Redelivered),
	)
	return nil
}

func (c Consumer) discardQueue() string {
	return c.Queue + discardQueueSuffix
}

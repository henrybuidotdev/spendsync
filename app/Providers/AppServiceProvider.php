<?php

namespace App\Providers;

use App\Mail\Inbox\MailboxClient;
use App\Mail\Inbox\WebklexGmailClient;
use App\Models\User;
use App\Parsing\ParserRegistry;
use App\Support\Demo;
use Illuminate\Auth\Events\Logout;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Foundation\DevCommands;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(ParserRegistry::class, fn () => ParserRegistry::fromConfig());

        $this->app->bind(MailboxClient::class, WebklexGmailClient::class);
    }

    public function boot(): void
    {
        $this->registerDevCommands();

        Event::listen(['eloquent.saving: *', 'eloquent.deleting: *'], function (string $event, array $payload): void {
            $model = $payload[0];

            if ($model instanceof Model) {
                Demo::ensureWritable($model);
            }
        });

        Event::listen(function (Logout $event): void {
            if (! $event->user instanceof User) {
                return;
            }

            if (! $event->user->viewing_demo) {
                return;
            }

            $event->user->update(['viewing_demo' => false]);
        });
    }

    private function registerDevCommands(): void
    {
        if (! $this->app->runningInConsole()) {
            return;
        }

        DevCommands::artisan('schedule:work', 'scheduler');

        if (config('queue.default') === 'redis') {
            return;
        }

        // Horizon swaps the queue worker out of `composer dev`, but it only works on Redis.
        DevCommands::except('horizon');
    }
}

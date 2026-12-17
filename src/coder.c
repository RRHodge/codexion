/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   coder.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: rarabeto <rarabeto@student.42antananarivo  +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/12/05 20:10:17 by rarabeto          #+#    #+#             */
/*   Updated: 2026/12/09 12:00:00 by rarabeto         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static long	get_request_key(t_coder *c)
{
	long	key;

	if (c->sim->params.scheduler == POLICY_FIFO)
	{
		pthread_mutex_lock(&c->sim->ticket_mutex);
		key = c->sim->next_ticket;
		c->sim->next_ticket++;
		pthread_mutex_unlock(&c->sim->ticket_mutex);
		return (key);
	}
	pthread_mutex_lock(&c->mutex);
	key = c->last_compile_start + c->sim->params.time_to_burnout;
	pthread_mutex_unlock(&c->mutex);
	return (key);
}

static int	take_dongles(t_coder *c)
{
	long	key;

	if (c->first == c->second)
	{
		while (!is_stopped(c->sim))
			usleep(500);
		return (0);
	}
	key = get_request_key(c);
	if (!dongles_take(c, key))
		return (0);
	log_state(c->sim, c->id, "has taken a dongle");
	log_state(c->sim, c->id, "has taken a dongle");
	return (1);
}

static void	compile(t_coder *c)
{
	pthread_mutex_lock(&c->mutex);
	c->last_compile_start = get_time_ms();
	pthread_mutex_unlock(&c->mutex);
	log_state(c->sim, c->id, "is compiling");
	smart_sleep(c->sim, c->sim->params.time_to_compile);
	pthread_mutex_lock(&c->mutex);
	c->nb_compiles++;
	pthread_mutex_unlock(&c->mutex);
}

static int	reached_goal(t_coder *c)
{
	int	done;

	pthread_mutex_lock(&c->mutex);
	done = (c->nb_compiles >= c->sim->params.nb_compiles_required);
	pthread_mutex_unlock(&c->mutex);
	return (done);
}

void	*coder_routine(void *arg)
{
	t_coder	*c;

	c = arg;
	while (!is_stopped(c->sim))
	{
		if (reached_goal(c))
		{
			usleep(500);
			continue ;
		}
		if (!take_dongles(c))
			break ;
		compile(c);
		dongle_release(c->sim, c->second);
		dongle_release(c->sim, c->first);
		if (reached_goal(c) || is_stopped(c->sim))
			continue ;
		log_state(c->sim, c->id, "is debugging");
		smart_sleep(c->sim, c->sim->params.time_to_debug);
		log_state(c->sim, c->id, "is refactoring");
		smart_sleep(c->sim, c->sim->params.time_to_refactor);
	}
	return (NULL);
}
